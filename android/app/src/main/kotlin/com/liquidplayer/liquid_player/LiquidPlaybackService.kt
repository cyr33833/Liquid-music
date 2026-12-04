package com.liquidplayer.liquid_player

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import androidx.annotation.OptIn
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.ForwardingPlayer
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.DefaultMediaNotificationProvider
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import java.io.ByteArrayOutputStream
import java.io.File

@OptIn(UnstableApi::class)
object LiquidAudioHost {
    private data class LoadedTrackMeta(
        val filePath: String,
        val title: String?,
        val artist: String?,
        val album: String?,
        val artworkPath: String?,
    )

    private var exoPlayer: ExoPlayer? = null
    private var forwardingPlayer: ForwardingPlayer? = null
    private var mediaSession: MediaSession? = null

    var currentPath: String? = null
        private set
    var currentVolume: Float = 1.0f
        private set
    var currentSpeed: Float = 1.0f
        private set

    private var lastLoadedTrack: LoadedTrackMeta? = null
    private var lastKnownPositionMs: Long = 0L
    private var lastPlaybackError: String? = null
    private var isLoadingMediaItem: Boolean = false
    private var hasNotifiedEndedForCurrentLoad: Boolean = false

    var onRemoteAction: ((String) -> Unit)? = null
    var onSnapshotChanged: ((Map<String, Any?>) -> Unit)? = null

    fun ensurePlayer(context: Context): ExoPlayer {
        exoPlayer?.let { return it }
        val appCtx = context.applicationContext
        val audioAttributes = AudioAttributes.Builder()
            .setUsage(C.USAGE_MEDIA)
            .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
            .build()
        val player = ExoPlayer.Builder(appCtx)
            .setAudioAttributes(audioAttributes, true)
            .setHandleAudioBecomingNoisy(true)
            .setWakeMode(C.WAKE_MODE_LOCAL)
            .build()

        player.addListener(object : Player.Listener {
            private fun updateTrackedPosition() {
                val pos = player.currentPosition
                if (pos > 0L) {
                    lastKnownPositionMs = pos
                }
            }

            private fun emitSnapshotIfAllowed() {
                if (isLoadingMediaItem) return
                updateTrackedPosition()
                val ended = player.playbackState == Player.STATE_ENDED
                if (ended) {
                    if (hasNotifiedEndedForCurrentLoad) return
                    hasNotifiedEndedForCurrentLoad = true
                } else if (player.playbackState == Player.STATE_READY && player.isPlaying) {
                    hasNotifiedEndedForCurrentLoad = false
                    lastPlaybackError = null
                }
                onSnapshotChanged?.invoke(buildSnapshot(player))
            }

            override fun onIsPlayingChanged(isPlaying: Boolean) {
                emitSnapshotIfAllowed()
            }

            override fun onPlaybackStateChanged(playbackState: Int) {
                emitSnapshotIfAllowed()
            }

            override fun onPlayerError(error: PlaybackException) {
                if (isLoadingMediaItem) return
                updateTrackedPosition()
                lastPlaybackError =
                    "${error.errorCodeName}: ${error.localizedMessage ?: "Playback failed"}"
                onSnapshotChanged?.invoke(buildSnapshot(player))
            }

            override fun onPositionDiscontinuity(
                oldPosition: Player.PositionInfo,
                newPosition: Player.PositionInfo,
                reason: Int,
            ) {
                if (reason == Player.DISCONTINUITY_REASON_SEEK && !isLoadingMediaItem) {
                    hasNotifiedEndedForCurrentLoad = false
                    updateTrackedPosition()
                    onSnapshotChanged?.invoke(buildSnapshot(player))
                }
            }
        })

        val bridge = object : ForwardingPlayer(player) {
            override fun getAvailableCommands(): Player.Commands {
                return super.getAvailableCommands()
                    .buildUpon()
                    .addAll(
                        Player.COMMAND_SEEK_TO_PREVIOUS,
                        Player.COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM,
                        Player.COMMAND_SEEK_TO_NEXT,
                        Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM,
                        Player.COMMAND_SEEK_IN_CURRENT_MEDIA_ITEM,
                    )
                    .build()
            }

            override fun isCommandAvailable(command: Int): Boolean {
                return when (command) {
                    Player.COMMAND_SEEK_TO_PREVIOUS,
                    Player.COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM,
                    Player.COMMAND_SEEK_TO_NEXT,
                    Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM -> true
                    else -> super.isCommandAvailable(command)
                }
            }

            override fun play() {
                LiquidAudioHost.play(appCtx)
            }

            override fun hasNextMediaItem(): Boolean = true

            override fun hasPreviousMediaItem(): Boolean = true

            override fun seekToNext() {
                onRemoteAction?.invoke("next")
            }

            override fun seekToNextMediaItem() {
                onRemoteAction?.invoke("next")
            }

            override fun seekToPrevious() {
                onRemoteAction?.invoke("previous")
            }

            override fun seekToPreviousMediaItem() {
                onRemoteAction?.invoke("previous")
            }
        }

        val launchIntent = Intent(appCtx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val sessionActivity = PendingIntent.getActivity(
            appCtx,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        exoPlayer = player
        forwardingPlayer = bridge
        mediaSession = MediaSession.Builder(appCtx, bridge)
            .setSessionActivity(sessionActivity)
            .build()
        return player
    }

    fun ensureSession(context: Context): MediaSession {
        ensurePlayer(context)
        return mediaSession!!
    }

    fun loadAndPlay(
        context: Context,
        filePath: String,
        title: String?,
        artist: String?,
        album: String?,
        artworkPath: String?,
        initialPositionMs: Long,
    ): Map<String, Any?> {
        val appCtx = context.applicationContext
        val player = ensurePlayer(appCtx)
        currentPath = filePath
        lastLoadedTrack = LoadedTrackMeta(
            filePath = filePath,
            title = title,
            artist = artist,
            album = album,
            artworkPath = artworkPath,
        )

        val uri = if (filePath.startsWith("content://") || filePath.startsWith("http")) {
            Uri.parse(filePath)
        } else {
            Uri.fromFile(File(filePath))
        }

        val metadataBuilder = MediaMetadata.Builder()
        if (!title.isNullOrBlank()) metadataBuilder.setTitle(title)
        if (!artist.isNullOrBlank()) metadataBuilder.setArtist(artist)
        if (!album.isNullOrBlank()) metadataBuilder.setAlbumTitle(album)

        val artBytes = loadScaledArtworkBytes(artworkPath)
        if (artBytes != null) {
            metadataBuilder.setArtworkData(artBytes, MediaMetadata.PICTURE_TYPE_FRONT_COVER)
        } else if (!artworkPath.isNullOrBlank()) {
            val artFile = File(artworkPath)
            if (artFile.exists()) {
                metadataBuilder.setArtworkUri(Uri.fromFile(artFile))
            }
        }

        val item = MediaItem.Builder()
            .setUri(uri)
            .setMediaMetadata(metadataBuilder.build())
            .build()

        isLoadingMediaItem = true
        hasNotifiedEndedForCurrentLoad = false
        lastPlaybackError = null
        val safeStartMs = initialPositionMs.coerceAtLeast(0L)
        lastKnownPositionMs = safeStartMs
        try {
            if (safeStartMs > 0L) {
                player.setMediaItem(item, safeStartMs)
            } else {
                player.setMediaItem(item)
            }
            player.volume = currentVolume.coerceAtMost(1.0f)
            if (currentSpeed != 1.0f) {
                player.playbackParameters = PlaybackParameters(currentSpeed)
            }
            player.prepare()
            player.play()
        } finally {
            isLoadingMediaItem = false
        }
        startServiceSafely(appCtx)
        return buildSnapshot(player)
    }

    fun play(context: Context): Map<String, Any?> {
        val appCtx = context.applicationContext
        val player = ensurePlayer(appCtx)
        val hasError = player.playerError != null
        val state = player.playbackState
        val noMedia = player.mediaItemCount == 0

        if (hasError || state == Player.STATE_IDLE || noMedia) {
            val savedMeta = lastLoadedTrack
            val resumeMs = player.currentPosition.takeIf { it > 0L } ?: lastKnownPositionMs
            if (savedMeta != null) {
                return loadAndPlay(
                    appCtx,
                    filePath = savedMeta.filePath,
                    title = savedMeta.title,
                    artist = savedMeta.artist,
                    album = savedMeta.album,
                    artworkPath = savedMeta.artworkPath,
                    initialPositionMs = resumeMs,
                )
            }
            if (!noMedia && !hasError) {
                lastPlaybackError = null
                if (resumeMs > 0L) {
                    player.seekTo(resumeMs)
                }
                player.prepare()
            }
        } else if (state == Player.STATE_ENDED) {
            hasNotifiedEndedForCurrentLoad = false
            lastPlaybackError = null
            lastKnownPositionMs = 0L
            player.seekTo(0L)
        } else {
            lastPlaybackError = null
        }

        player.play()
        if (currentPath != null) {
            startServiceSafely(appCtx)
        }
        return buildSnapshot(player)
    }

    fun pause(context: Context): Map<String, Any?> {
        val player = ensurePlayer(context)
        val pos = player.currentPosition
        if (pos > 0L) {
            lastKnownPositionMs = pos
        }
        player.pause()
        return buildSnapshot(player)
    }

    fun stop(context: Context): Map<String, Any?> {
        val player = ensurePlayer(context)
        hasNotifiedEndedForCurrentLoad = false
        lastPlaybackError = null
        lastKnownPositionMs = 0L
        player.stop()
        player.seekTo(0)
        return buildSnapshot(player)
    }

    fun seek(context: Context, positionMs: Long): Map<String, Any?> {
        val player = ensurePlayer(context)
        val safePos = positionMs.coerceAtLeast(0L)
        hasNotifiedEndedForCurrentLoad = false
        lastPlaybackError = null
        lastKnownPositionMs = safePos
        player.seekTo(safePos)
        return buildSnapshot(player)
    }

    fun setVolume(context: Context, volume: Float): Map<String, Any?> {
        val player = ensurePlayer(context)
        val clamped = volume.coerceIn(0f, 1.5f)
        currentVolume = clamped
        player.volume = clamped.coerceAtMost(1.0f)
        return buildSnapshot(player)
    }

    fun setSpeed(context: Context, speed: Float): Map<String, Any?> {
        val player = ensurePlayer(context)
        val clamped = speed.coerceIn(0.25f, 3.0f)
        currentSpeed = clamped
        player.playbackParameters = PlaybackParameters(clamped)
        return buildSnapshot(player)
    }

    fun getSnapshot(context: Context): Map<String, Any?> {
        val player = ensurePlayer(context)
        val pos = player.currentPosition
        if (pos > 0L) {
            lastKnownPositionMs = pos
        }
        return buildSnapshot(player)
    }

    fun isActivelyPlaying(): Boolean {
        val player = exoPlayer ?: return false
        return player.isPlaying ||
            (player.playWhenReady &&
                player.playbackState != Player.STATE_ENDED &&
                player.playbackState != Player.STATE_IDLE)
    }

    private fun startServiceSafely(appCtx: Context) {
        try {
            val intent = Intent(appCtx, LiquidPlaybackService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                appCtx.startForegroundService(intent)
            } else {
                appCtx.startService(intent)
            }
        } catch (_: Throwable) {
            try {
                appCtx.startService(Intent(appCtx, LiquidPlaybackService::class.java))
            } catch (_: Throwable) {}
        }
    }

    private fun loadScaledArtworkBytes(artworkPath: String?): ByteArray? {
        if (artworkPath.isNullOrBlank()) return null
        val file = File(artworkPath)
        if (!file.exists()) return null
        return try {
            val boundsOpts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.absolutePath, boundsOpts)
            val maxSide = maxOf(boundsOpts.outWidth, boundsOpts.outHeight)
            var sampleSize = 1
            while (maxSide / sampleSize > 1024) {
                sampleSize *= 2
            }
            val decodeOpts = BitmapFactory.Options().apply { inSampleSize = sampleSize }
            val decoded = BitmapFactory.decodeFile(file.absolutePath, decodeOpts) ?: return null
            val targetMax = 512
            val finalBitmap = if (decoded.width > targetMax || decoded.height > targetMax) {
                val scale = targetMax.toFloat() / maxOf(decoded.width, decoded.height)
                val w = (decoded.width * scale).toInt().coerceAtLeast(1)
                val h = (decoded.height * scale).toInt().coerceAtLeast(1)
                Bitmap.createScaledBitmap(decoded, w, h, true).also {
                    if (it !== decoded) decoded.recycle()
                }
            } else {
                decoded
            }
            val out = ByteArrayOutputStream()
            finalBitmap.compress(Bitmap.CompressFormat.JPEG, 88, out)
            finalBitmap.recycle()
            out.toByteArray()
        } catch (_: Throwable) {
            null
        }
    }

    fun buildSnapshot(player: ExoPlayer): Map<String, Any?> {
        val duration = player.duration.takeIf { it != C.TIME_UNSET && it > 0 } ?: 0L
        val currentPos = player.currentPosition.coerceAtLeast(0L)
        val position = if (currentPos > 0L) currentPos else lastKnownPositionMs
        val completed = player.playbackState == Player.STATE_ENDED
        val prepared = player.playbackState != Player.STATE_IDLE &&
            player.mediaItemCount > 0 &&
            player.playerError == null
        val activePlaying = player.isPlaying ||
            (player.playWhenReady &&
                player.playbackState != Player.STATE_ENDED &&
                player.playbackState != Player.STATE_IDLE &&
                player.playerError == null)
        val err = lastPlaybackError ?: player.playerError?.let {
            "${it.errorCodeName}: ${it.localizedMessage ?: "Playback failed"}"
        }
        return mapOf(
            "currentPath" to currentPath,
            "isPlaying" to activePlaying,
            "isCompleted" to completed,
            "isPrepared" to prepared,
            "positionMs" to position,
            "durationMs" to duration,
            "volume" to currentVolume.toDouble(),
            "speed" to currentSpeed.toDouble(),
            "backendName" to "AndroidX Media3 ExoPlayer",
            "lastError" to err,
        )
    }

    fun release() {
        exoPlayer?.currentPosition?.let { pos ->
            if (pos > 0L) lastKnownPositionMs = pos
        }
        isLoadingMediaItem = false
        hasNotifiedEndedForCurrentLoad = false
        lastPlaybackError = null
        mediaSession?.release()
        mediaSession = null
        forwardingPlayer = null
        exoPlayer?.release()
        exoPlayer = null
    }
}

@OptIn(UnstableApi::class)
class LiquidPlaybackService : MediaSessionService() {
    override fun onCreate() {
        super.onCreate()
        val notificationProvider = DefaultMediaNotificationProvider(this).apply {
            setSmallIcon(R.drawable.ic_stat_music_note)
        }
        setMediaNotificationProvider(notificationProvider)
        addSession(LiquidAudioHost.ensureSession(applicationContext))
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? {
        return LiquidAudioHost.ensureSession(applicationContext)
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        if (!LiquidAudioHost.isActivelyPlaying()) {
            stopSelf()
        }
    }

    override fun onDestroy() {
        LiquidAudioHost.release()
        super.onDestroy()
    }
}
