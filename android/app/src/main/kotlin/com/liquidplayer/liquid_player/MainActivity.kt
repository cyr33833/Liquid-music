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
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val REQUEST_AUDIO_PERMISSION = 4001
        private const val REQUEST_PICK_DIRECTORY = 4002
        private const val REQUEST_NOTIFICATION_PERMISSION = 4003
    }

    private var audioChannel: MethodChannel? = null
    private var hasRequestedNotificationPermission = false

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

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.liquidplayer.liquid_player/audio_engine"
        )
        audioChannel = channel
        channel.setMethodCallHandler { call, result ->
            handleAudioMethod(call, result)
        }

        LiquidAudioHost.onRemoteAction = { action ->
            runOnUiThread {
                audioChannel?.invokeMethod("onRemoteAction", mapOf("action" to action))
            }
        }
        LiquidAudioHost.onSnapshotChanged = { snapshot ->
            runOnUiThread {
                audioChannel?.invokeMethod("onPlaybackStateChanged", snapshot)
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.liquidplayer.liquid_player/system"
        ).setMethodCallHandler { call, result ->
            handleSystemMethod(call, result)
        }
    }

    private fun ensureNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        if (hasRequestedNotificationPermission) return
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
            return
        }
        hasRequestedNotificationPermission = true
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQUEST_NOTIFICATION_PERMISSION
        )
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
                    hasRequestedNotificationPermission = true
                    arrayOf(
                        Manifest.permission.READ_MEDIA_AUDIO,
                        Manifest.permission.READ_MEDIA_IMAGES,
                        Manifest.permission.POST_NOTIFICATIONS,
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
                val initialPositionMs =
                    call.argument<Number>("initialPositionMs")?.toLong() ?: 0L

                ensureNotificationPermissionIfNeeded()
                result.success(
                    LiquidAudioHost.loadAndPlay(
                        applicationContext,
                        filePath = filePath,
                        title = title,
                        artist = artist,
                        album = album,
                        artworkPath = artworkPath,
                        initialPositionMs = initialPositionMs,
                    )
                )
            }
            "play" -> result.success(LiquidAudioHost.play(applicationContext))
            "pause" -> result.success(LiquidAudioHost.pause(applicationContext))
            "stop" -> result.success(LiquidAudioHost.stop(applicationContext))
            "seek" -> {
                val positionMs =
                    (call.argument<Number>("positionMs")?.toLong() ?: 0L).coerceAtLeast(0L)
                result.success(LiquidAudioHost.seek(applicationContext, positionMs))
            }
            "setVolume" -> {
                val volume = (call.argument<Number>("volume")?.toFloat() ?: 1.0f)
                result.success(LiquidAudioHost.setVolume(applicationContext, volume))
            }
            "setSpeed" -> {
                val speed = (call.argument<Number>("speed")?.toFloat() ?: 1.0f)
                result.success(LiquidAudioHost.setSpeed(applicationContext, speed))
            }
            "getSnapshot" -> result.success(LiquidAudioHost.getSnapshot(applicationContext))
            else -> result.notImplemented()
        }
    }

    override fun onDestroy() {
        pendingPermissionResult = null
        pendingPickerResult = null
        LiquidAudioHost.onRemoteAction = null
        LiquidAudioHost.onSnapshotChanged = null
        audioChannel?.setMethodCallHandler(null)
        audioChannel = null
        super.onDestroy()
    }
}
