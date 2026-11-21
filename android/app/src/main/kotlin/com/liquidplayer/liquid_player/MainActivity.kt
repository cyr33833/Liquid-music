package com.liquidplayer.liquid_player

import android.net.Uri
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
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
    private var exoPlayer: ExoPlayer? = null
    private var mediaSession: MediaSession? = null
    private var currentPath: String? = null
    private var currentVolume: Float = 1.0f
    private var currentSpeed: Float = 1.0f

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
                currentPath = filePath
                val uri = if (filePath.startsWith("content://") || filePath.startsWith("http")) {
                    Uri.parse(filePath)
                } else {
                    Uri.fromFile(File(filePath))
                }
                player.setMediaItem(MediaItem.fromUri(uri))
                player.prepare()
                player.play()
                result.success(buildSnapshot(player))
            }
            "play" -> {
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
        return mapOf(
            "currentPath" to currentPath,
            "isPlaying" to player.isPlaying,
            "isCompleted" to completed,
            "positionMs" to position,
            "durationMs" to duration,
            "volume" to currentVolume.toDouble(),
            "speed" to currentSpeed.toDouble(),
            "backendName" to "AndroidX Media3 ExoPlayer"
        )
    }

    override fun onDestroy() {
        mediaSession?.release()
        mediaSession = null
        exoPlayer?.release()
        exoPlayer = null
        super.onDestroy()
    }
}
