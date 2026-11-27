package com.liquidplayer.liquid_player

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.DocumentsContract
import android.view.Display
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.MediaSession
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val REQUEST_AUDIO_PERMISSION = 4001
        private const val REQUEST_PICK_DIRECTORY = 4002
    }

    private var exoPlayer: ExoPlayer? = null
    private var mediaSession: MediaSession? = null
    private var currentPath: String? = null
    private var currentVolume: Float = 1.0f
    private var currentSpeed: Float = 1.0f

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingPickerResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestHighestRefreshRate()
    }

    private fun requestHighestRefreshRate() {
        try {
            val activeDisplay: Display? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display
            } else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            }
            val currentMode = activeDisplay?.mode ?: return
            val bestMode = activeDisplay.supportedModes
                .filter {
                    it.physicalWidth == currentMode.physicalWidth &&
                        it.physicalHeight == currentMode.physicalHeight
                }
                .maxByOrNull { it.refreshRate }
                ?: return
            if (bestMode.modeId != currentMode.modeId) {
                window.attributes = window.attributes.apply {
                    preferredDisplayModeId = bestMode.modeId
                }
            }
        } catch (_: Throwable) {}
    }

    private fun ensurePlayer(): ExoPlayer {
        exoPlayer?.let { return it }
        val audioAttributes = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
            .build()
        val player = ExoPlayer.Builder(applicationContext)
            .setAudioAttributes(audioAttributes, true)
            .setHandleAudioBecomingNoisy(true)
            .build()
        exoPlayer = player
        if (mediaSession == null) {
            mediaSession = MediaSession.Builder(applicationContext, player).build()
        }
        return player
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.liquidplayer.liquid_player/audio_engine"
        ).setMethodCallHandler { call, result ->
            handleAudioMethod(call, result)
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.liquidplayer.liquid_player/system"
        ).setMethodCallHandler { call, result ->
            handleSystemMethod(call, result)
        }
    }

    private fun requiredAudioPermission(): String {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
    }

    private fun hasAudioPermission(): Boolean {
        return checkSelfPermission(requiredAudioPermission()) == PackageManager.PERMISSION_GRANTED
    }

    private fun handleSystemMethod(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getAppPaths" -> {
                val musicDir = Environment
                    .getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC)
                    ?.absolutePath ?: "/storage/emulated/0/Music"
                val cacheDir = File(applicationContext.cacheDir, "artwork_cache").apply {
                    if (!exists()) mkdirs()
                }
                val filesDir = File(applicationContext.filesDir, "liquid_player").apply {
                    if (!exists()) mkdirs()
                }
                result.success(
                    mapOf(
                        "filesDir" to filesDir.absolutePath,
                        "artworkCacheDir" to cacheDir.absolutePath,
                        "defaultMusicDir" to musicDir,
                    )
                )
            }
            "hasAudioPermission" -> {
                result.success(hasAudioPermission())
            }
            "requestAudioPermission" -> {
                if (hasAudioPermission()) {
                    result.success(true)
                    return
                }
                pendingPermissionResult?.error("CANCELLED", "Superseded", null)
                pendingPermissionResult = result
                val perms = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    arrayOf(
                        Manifest.permission.READ_MEDIA_AUDIO,
                        Manifest.permission.READ_MEDIA_IMAGES,
                    )
                } else {
                    arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
                }
                requestPermissions(perms, REQUEST_AUDIO_PERMISSION)
            }
            "pickDirectory" -> {
                pendingPickerResult?.success(null)
                pendingPickerResult = result
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                    addFlags(
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                            Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                    )
                }
                @Suppress("DEPRECATION")
                startActivityForResult(intent, REQUEST_PICK_DIRECTORY)
            }
            else -> result.notImplemented()
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_AUDIO_PERMISSION) {
            val granted = hasAudioPermission()
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_PICK_DIRECTORY) {
            val res = pendingPickerResult
            pendingPickerResult = null
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                res?.success(null)
                return
            }
            val uri = data.data!!
            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                )
            } catch (_: Throwable) {}
            when (val resolved = resolveTreeUriStrict(uri)) {
                is TreeResolveResult.Path -> res?.success(resolved.path)
                is TreeResolveResult.Failure -> res?.error(resolved.code, resolved.message, null)
            }
        }
    }

    private sealed interface TreeResolveResult {
        data class Path(val path: String) : TreeResolveResult
        data class Failure(val code: String, val message: String) : TreeResolveResult
    }

    private fun isBlockedStorageRoot(path: String): Boolean {
        val normalized = path.trim().replace('\\', '/').trimEnd('/').ifEmpty { "/" }
        val lower = normalized.lowercase()
        if (lower == "/" || lower == "/storage" || lower == "/storage/emulated" ||
            lower == "/storage/emulated/0" || lower == "/sdcard" || lower == "/storage/self/primary"
        ) {
            return true
        }
        val extRoot = Environment.getExternalStorageDirectory().absolutePath
            .replace('\\', '/').trimEnd('/').lowercase()
        return lower == extRoot
    }

    private fun resolveTreeUriStrict(uri: Uri): TreeResolveResult {
        val authority = uri.authority ?: ""
        val docId = try {
            DocumentsContract.getTreeDocumentId(uri)
        } catch (_: Throwable) {
            null
        } ?: return TreeResolveResult.Failure(
            "UNRESOLVABLE_DIRECTORY",
            "无法解析所选文件夹路径，请选择本机内部存储中的具体子目录"
        )

        val extBase = Environment.getExternalStorageDirectory().absolutePath.trimEnd('/')
        var candidate: String? = null

        if (docId.startsWith("primary:")) {
            val rel = docId.removePrefix("primary:").trim('/')
            if (rel.isEmpty()) {
                return TreeResolveResult.Failure(
                    "ROOT_STORAGE_BLOCKED",
                    "不能直接扫描手机存储根目录，请选择具体的音乐子文件夹"
                )
            }
            candidate = "$extBase/$rel"
        } else if (docId.startsWith("home:")) {
            val rel = docId.removePrefix("home:").trim('/')
            candidate = if (rel.isEmpty()) {
                "$extBase/Documents"
            } else {
                "$extBase/Documents/$rel"
            }
        } else if (docId.startsWith("raw:")) {
            candidate = docId.removePrefix("raw:").trimEnd('/')
        } else if (authority == "com.android.externalstorage.documents" && docId.contains(':')) {
            val idx = docId.indexOf(':')
            val volumeId = docId.substring(0, idx).trim('/')
            val rel = docId.substring(idx + 1).trim('/')
            if (volumeId.isNotEmpty()) {
                if (rel.isEmpty()) {
                    return TreeResolveResult.Failure(
                        "ROOT_STORAGE_BLOCKED",
                        "不能直接扫描存储卡根目录，请选择具体的音乐子文件夹"
                    )
                }
                candidate = "/storage/$volumeId/$rel"
            }
        }

        val rawPath = candidate?.trim()?.trimEnd('/')
        if (rawPath.isNullOrEmpty()) {
            return TreeResolveResult.Failure(
                "UNRESOLVABLE_DIRECTORY",
                "无法解析所选文件夹路径，请选择本机内部存储中的具体子目录"
            )
        }

        val dirFile = File(rawPath)
        val canonicalOrAbs = try {
            dirFile.canonicalPath
        } catch (_: Throwable) {
            dirFile.absolutePath
        }

        if (isBlockedStorageRoot(rawPath) || isBlockedStorageRoot(canonicalOrAbs)) {
            return TreeResolveResult.Failure(
                "ROOT_STORAGE_BLOCKED",
                "不能直接扫描手机存储根目录，请选择具体的音乐子文件夹"
            )
        }

        if (!dirFile.exists() || !dirFile.isDirectory) {
            return TreeResolveResult.Failure(
                "UNRESOLVABLE_DIRECTORY",
                "无法解析所选文件夹路径，请选择本机内部存储中的具体子目录"
            )
        }

        return TreeResolveResult.Path(canonicalOrAbs)
    }

    private fun handleAudioMethod(call: MethodCall, result: MethodChannel.Result) {
        val player = ensurePlayer()
        when (call.method) {
            "loadAndPlay" -> {
                val filePath = call.argument<String>("filePath")
                if (filePath.isNullOrBlank()) {
                    result.error("INVALID_PATH", "filePath is required", null)
                    return
                }
                val title = call.argument<String>("title")
                val artist = call.argument<String>("artist")
                val album = call.argument<String>("album")
                val artworkPath = call.argument<String>("artworkPath")

                currentPath = filePath
                val uri = if (filePath.startsWith("content://") || filePath.startsWith("http")) {
                    Uri.parse(filePath)
                } else {
                    Uri.fromFile(File(filePath))
                }
                val metadataBuilder = MediaMetadata.Builder()
                if (!title.isNullOrBlank()) metadataBuilder.setTitle(title)
                if (!artist.isNullOrBlank()) metadataBuilder.setArtist(artist)
                if (!album.isNullOrBlank()) metadataBuilder.setAlbumTitle(album)
                if (!artworkPath.isNullOrBlank()) {
                    val artFile = File(artworkPath)
                    if (artFile.exists()) {
                        metadataBuilder.setArtworkUri(Uri.fromFile(artFile))
                    }
                }
                val item = MediaItem.Builder()
                    .setUri(uri)
                    .setMediaMetadata(metadataBuilder.build())
                    .build()

                player.setMediaItem(item)
                player.prepare()
                player.play()
                result.success(buildSnapshot(player))
            }
            "play" -> {
                if (player.playbackState == Player.STATE_ENDED) {
                    player.seekTo(0)
                }
                player.play()
                result.success(buildSnapshot(player))
            }
            "pause" -> {
                player.pause()
                result.success(buildSnapshot(player))
            }
            "stop" -> {
                player.stop()
                player.seekTo(0)
                result.success(buildSnapshot(player))
            }
            "seek" -> {
                val positionMs = (call.argument<Number>("positionMs")?.toLong() ?: 0L).coerceAtLeast(0L)
                player.seekTo(positionMs)
                result.success(buildSnapshot(player))
            }
            "setVolume" -> {
                val volume = (call.argument<Number>("volume")?.toFloat() ?: 1.0f).coerceIn(0f, 1.5f)
                currentVolume = volume
                player.volume = volume.coerceAtMost(1.0f)
                result.success(buildSnapshot(player))
            }
            "setSpeed" -> {
                val speed = (call.argument<Number>("speed")?.toFloat() ?: 1.0f).coerceIn(0.25f, 3.0f)
                currentSpeed = speed
                player.playbackParameters = PlaybackParameters(speed)
                result.success(buildSnapshot(player))
            }
            "getSnapshot" -> {
                result.success(buildSnapshot(player))
            }
            else -> result.notImplemented()
        }
    }

    private fun buildSnapshot(player: ExoPlayer): Map<String, Any?> {
        val duration = player.duration.takeIf { it != C.TIME_UNSET && it > 0 } ?: 0L
        val position = player.currentPosition.coerceAtLeast(0L)
        val completed = player.playbackState == Player.STATE_ENDED
        val activePlaying = player.isPlaying ||
            (player.playWhenReady &&
                player.playbackState != Player.STATE_ENDED &&
                player.playbackState != Player.STATE_IDLE)
        return mapOf(
            "currentPath" to currentPath,
            "isPlaying" to activePlaying,
            "isCompleted" to completed,
            "positionMs" to position,
            "durationMs" to duration,
            "volume" to currentVolume.toDouble(),
            "speed" to currentSpeed.toDouble(),
            "backendName" to "AndroidX Media3 ExoPlayer"
        )
    }

    override fun onDestroy() {
        pendingPermissionResult = null
        pendingPickerResult = null
        mediaSession?.release()
        mediaSession = null
        exoPlayer?.release()
        exoPlayer = null
        super.onDestroy()
    }
}
