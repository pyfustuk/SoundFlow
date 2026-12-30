package com.soundflow.soundflow

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.provider.Settings
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceActivity
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.soundflow.soundflow/native"
        private const val SHARE_EVENT_CHANNEL = "com.soundflow.soundflow/share_events"
        private const val DOWNLOAD_PROGRESS_CHANNEL = "com.soundflow.soundflow/download_progress"
        private const val VOICE_EVENT_CHANNEL = "com.soundflow.soundflow/voice_events"
        private const val OVERLAY_EVENT_CHANNEL = "com.soundflow.soundflow/overlay_events"
        private const val REQ_POST_NOTIFICATIONS = 4102
        private const val REQ_PICK_MEDIA = 4103
        private const val REQ_RECORD_AUDIO = 4104
        private const val REQ_VOICE_INTENT = 4105
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val initMutex = Mutex()
    @Volatile
    private var ytdlpReady = false
    private var ytdlpInitError: String? = null

    private var initialSharedText: String? = null
    private var shareEventSink: EventChannel.EventSink? = null
    private var downloadProgressSink: EventChannel.EventSink? = null
    private var voiceEventSink: EventChannel.EventSink? = null
    private var overlayEventSink: EventChannel.EventSink? = null
    private var pendingPickResult: MethodChannel.Result? = null
    private var speechRecognizer: SpeechRecognizer? = null
    private var pendingVoiceLocale: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        initialSharedText = extractSharedText(intent)
        mainHandler.postDelayed({
            if (!isFinishing && !isDestroyed) {
                requestNotificationPermissionIfNeeded()
            }
        }, 700)
        // Warm up yt-dlp runtime asynchronously without running a heavy network update lock on startup.
        scope.launch {
            ensureYoutubeDlInitialized()
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val shared = extractSharedText(intent)
        if (!shared.isNullOrBlank()) {
            val sink = shareEventSink
            if (sink != null) {
                sink.success(shared)
            } else {
                initialSharedText = shared
            }
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_PICK_MEDIA) {
            val result = pendingPickResult
            pendingPickResult = null
            if (result == null) return
            if (resultCode != Activity.RESULT_OK || data == null) {
                result.success(emptyList<Map<String, Any?>>())
                return
            }

            val uris = mutableListOf<Uri>()
            val clipData = data.clipData
            if (clipData != null) {
                for (i in 0 until clipData.itemCount) {
                    clipData.getItemAt(i)?.uri?.let { uris.add(it) }
                }
            } else {
                data.data?.let { uris.add(it) }
            }

            if (uris.isEmpty()) {
                result.success(emptyList<Map<String, Any?>>())
                return
            }

            scope.launch {
                try {
                    val imported = withContext(Dispatchers.IO) {
                        uris.mapNotNull { importLocalUri(it) }
                    }
                    result.success(imported)
                } catch (t: Throwable) {
                    result.error("PICK_MEDIA_ERROR", t.message ?: t.toString(), null)
                }
            }
        } else if (requestCode == REQ_VOICE_INTENT) {
            if (resultCode == Activity.RESULT_OK && data != null) {
                val matches = data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                val best = matches?.firstOrNull()?.trim().orEmpty()
                if (best.isNotEmpty()) {
                    emitVoiceEvent(mapOf("type" to "result", "text" to best))
                } else {
                    emitVoiceEvent(mapOf("type" to "error", "message" to "no_match"))
                }
            } else {
                emitVoiceEvent(mapOf("type" to "error", "message" to "cancelled"))
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_RECORD_AUDIO) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            val localeTag = pendingVoiceLocale
            pendingVoiceLocale = null
            if (granted) {
                startVoiceInternal(localeTag ?: "uk-UA")
            } else {
                emitVoiceEvent(mapOf("type" to "error", "message" to "permission_denied"))
            }
        }
    }

    override fun onDestroy() {
        stopVoiceInternal()
        scope.cancel()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    shareEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    shareEventSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, DOWNLOAD_PROGRESS_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    downloadProgressSink = events
                }

                override fun onCancel(arguments: Any?) {
                    downloadProgressSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, VOICE_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    voiceEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    voiceEventSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, OVERLAY_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    overlayEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    overlayEventSink = null
                }
            })

        FloatingPlayerOverlayService.onOverlayAction = { action ->
            mainHandler.post {
                overlayEventSink?.success(action)
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialSharedText" -> {
                        val value = initialSharedText
                        initialSharedText = null
                        result.success(value)
                    }

                    "pickMediaFiles" -> {
                        if (pendingPickResult != null) {
                            result.error("PICKER_BUSY", "File picker already open", null)
                            return@setMethodCallHandler
                        }
                        pendingPickResult = result
                        try {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                                putExtra(
                                    Intent.EXTRA_MIME_TYPES,
                                    arrayOf("audio/*", "video/*")
                                )
                                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                            }
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, REQ_PICK_MEDIA)
                        } catch (t: Throwable) {
                            pendingPickResult = null
                            result.error("PICKER_OPEN_ERROR", t.message ?: t.toString(), null)
                        }
                    }

                    "downloadHttpChunkedNative" -> {
                        val trackId = call.argument<String>("trackId") ?: ""
                        val url = call.argument<String>("url")?.trim().orEmpty()
                        val outputPath = call.argument<String>("outputPath")?.trim().orEmpty()
                        val headers = call.argument<Map<String, String>>("headers") ?: emptyMap()
                        if (url.isEmpty() || outputPath.isEmpty()) {
                            result.error("INVALID_ARGS", "URL or outputPath is empty", null)
                            return@setMethodCallHandler
                        }
                        scope.launch {
                            try {
                                val bytes = withContext(Dispatchers.IO) {
                                    downloadRangeNative(trackId, url, outputPath, headers)
                                }
                                result.success(bytes)
                            } catch (t: Throwable) {
                                result.error("NATIVE_HTTP_ERROR", t.message ?: t.toString(), null)
                            }
                        }
                    }

                    "getExtractorStatus" -> {
                        scope.launch {
                            val ok = ensureYoutubeDlInitialized()
                            result.success(
                                mapOf(
                                    "ready" to ok,
                                    "engine" to "youtubedl-android",
                                    "error" to ytdlpInitError
                                )
                            )
                        }
                    }

                    "updateYoutubeDl" -> {
                        scope.launch {
                            val ok = ensureYoutubeDlInitialized()
                            if (!ok) {
                                result.success(
                                    mapOf(
                                        "success" to false,
                                        "status" to (ytdlpInitError ?: "Init failed")
                                    )
                                )
                                return@launch
                            }
                            val status = updateYoutubeDlInternal()
                            result.success(status)
                        }
                    }

                    "extractTrackJson" -> {
                        val url = call.argument<String>("url")?.trim().orEmpty()
                        val maxBitrate = call.argument<Int>("maxBitrateKbps") ?: 160
                        if (url.isEmpty()) {
                            result.error("INVALID_ARGS", "URL is empty", null)
                            return@setMethodCallHandler
                        }
                        scope.launch {
                            try {
                                val ok = ensureYoutubeDlInitialized()
                                if (!ok) {
                                    result.error(
                                        "YTDLP_INIT_ERROR",
                                        ytdlpInitError ?: "yt-dlp init failed",
                                        null
                                    )
                                    return@launch
                                }
                                val json = withTimeout(45_000L) {
                                    withContext(Dispatchers.IO) {
                                        val formatExpr = if (maxBitrate <= 80) {
                                            "bestaudio[abr<=85][ext=m4a]/bestaudio[ext=m4a]/bestaudio[ext=webm]/bestaudio/best"
                                        } else {
                                            "bestaudio[ext=m4a]/bestaudio[ext=webm]/bestaudio/best"
                                        }
                                        extractWithClientFallback(url, formatExpr)
                                    }
                                }
                                result.success(json)
                            } catch (t: Throwable) {
                                result.error(
                                    "YTDLP_EXTRACT_ERROR",
                                    t.message ?: t.toString(),
                                    null
                                )
                            }
                        }
                    }

                    "downloadAudioNative" -> {
                        val trackId = call.argument<String>("trackId")?.trim().orEmpty()
                        val url = call.argument<String>("url")?.trim().orEmpty()
                        val maxBitrate = call.argument<Int>("maxBitrateKbps") ?: 160
                        if (url.isEmpty() || trackId.isEmpty()) {
                            result.error("INVALID_ARGS", "URL or trackId is empty", null)
                            return@setMethodCallHandler
                        }
                        scope.launch {
                            val audioDir = File(filesDir, "soundflow_cache/audio").apply { mkdirs() }
                            try {
                                val ok = ensureYoutubeDlInitialized()
                                if (!ok) {
                                    result.error(
                                        "YTDLP_INIT_ERROR",
                                        ytdlpInitError ?: "yt-dlp init failed",
                                        null
                                    )
                                    return@launch
                                }
                                val formatExpr = if (maxBitrate <= 80) {
                                    "bestaudio[abr<=85][ext=m4a]/bestaudio[ext=m4a]/bestaudio[ext=webm]/bestaudio/best"
                                } else {
                                    "bestaudio[ext=m4a]/bestaudio[ext=webm]/bestaudio/best"
                                }
                                val resolvedPath = downloadWithClientFallback(
                                    trackId = trackId,
                                    url = url,
                                    audioDir = audioDir,
                                    formatExpr = formatExpr
                                )
                                result.success(resolvedPath)
                            } catch (t: Throwable) {
                                cleanupBrokenByPrefix(audioDir, trackId)
                                result.error(
                                    "YTDLP_DOWNLOAD_ERROR",
                                    t.message ?: t.toString(),
                                    null
                                )
                            }
                        }
                    }

                    "extractPlaylistJson" -> {
                        val url = call.argument<String>("url")?.trim().orEmpty()
                        val limit = call.argument<Int>("limit") ?: 60
                        if (url.isEmpty()) {
                            result.error("INVALID_ARGS", "URL is empty", null)
                            return@setMethodCallHandler
                        }
                        scope.launch {
                            try {
                                val ok = ensureYoutubeDlInitialized()
                                if (!ok) {
                                    result.error(
                                        "YTDLP_INIT_ERROR",
                                        ytdlpInitError ?: "yt-dlp init failed",
                                        null
                                    )
                                    return@launch
                                }
                                val json = withContext(Dispatchers.IO) {
                                    val req = YoutubeDLRequest(url).apply {
                                        addOption("--flat-playlist")
                                        addOption("--force-ipv4")
                                        addOption("--no-check-certificates")
                                        addOption("--no-warnings")
                                        addOption("--socket-timeout", "15")
                                        addOption("--playlist-end", limit.toString())
                                        addOption("-J")
                                    }
                                    executeYtdlpWithWatchdog(
                                        req,
                                        "pl_${System.currentTimeMillis()}",
                                        30_000L
                                    )
                                }
                                result.success(json)
                            } catch (t: Throwable) {
                                result.error(
                                    "YTDLP_PLAYLIST_ERROR",
                                    t.message ?: t.toString(),
                                    null
                                )
                            }
                        }
                    }

                    "startVoiceRecognition" -> {
                        val localeTag = call.argument<String>("locale")?.trim().orEmpty()
                            .ifEmpty { "uk-UA" }
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.RECORD_AUDIO
                        ) == PackageManager.PERMISSION_GRANTED
                        if (!granted) {
                            pendingVoiceLocale = localeTag
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.RECORD_AUDIO),
                                REQ_RECORD_AUDIO
                            )
                            result.success(true)
                        } else {
                            startVoiceInternal(localeTag)
                            result.success(true)
                        }
                    }

                    "stopVoiceRecognition" -> {
                        stopVoiceInternal()
                        result.success(true)
                    }

                    "getAppInfo" -> {
                        val ver = try {
                            packageManager.getPackageInfo(packageName, 0).versionName ?: "2.0.0"
                        } catch (_: Throwable) {
                            "2.0.0"
                        }
                        result.success(
                            mapOf(
                                "version" to ver,
                                "cacheDir" to cacheDir.absolutePath,
                                "deviceModel" to "${Build.MANUFACTURER} ${Build.MODEL}",
                                "sdkInt" to Build.VERSION.SDK_INT
                            )
                        )
                    }

                    "installApk" -> {
                        val path = call.argument<String>("path") ?: ""
                        val apkFile = File(path)
                        if (!apkFile.exists()) {
                            result.success("file_missing")
                            return@setMethodCallHandler
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                            !packageManager.canRequestPackageInstalls()
                        ) {
                            val permIntent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(permIntent)
                            result.success("need_permission")
                            return@setMethodCallHandler
                        }
                        try {
                            val uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                apkFile
                            )
                            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(
                                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                        Intent.FLAG_ACTIVITY_NEW_TASK
                                )
                            }
                            startActivity(installIntent)
                            result.success("started")
                        } catch (e: Throwable) {
                            result.error("INSTALL_ERROR", e.message, null)
                        }
                    }

                    "openUrl" -> {
                        val url = call.argument<String>("url")?.trim().orEmpty()
                        if (url.isEmpty()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Throwable) {
                            result.success(false)
                        }
                    }

                    "getOverlayStatus" -> {
                        result.success(
                            mapOf(
                                "permission" to Settings.canDrawOverlays(this),
                                "running" to (FloatingPlayerOverlayService.instance != null)
                            )
                        )
                    }

                    "requestOverlayPermission" -> {
                        if (Settings.canDrawOverlays(this)) {
                            result.success(true)
                        } else {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                Uri.parse("package:$packageName")
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(false)
                        }
                    }

                    "startFloatingOverlay" -> {
                        if (!Settings.canDrawOverlays(this)) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val intent = Intent(this, FloatingPlayerOverlayService::class.java).apply {
                            action = FloatingPlayerOverlayService.ACTION_START
                            putExtra("title", call.argument<String>("title") ?: "SoundFlow")
                            putExtra("artist", call.argument<String>("artist") ?: "")
                            putExtra("isPlaying", call.argument<Boolean>("isPlaying") ?: false)
                            putExtra("progress", call.argument<Int>("progress") ?: 0)
                            putExtra("style", call.argument<String>("style") ?: "card")
                            putExtra("opacity", (call.argument<Double>("opacity") ?: 0.96).toFloat())
                        }
                        startService(intent)
                        result.success(true)
                    }

                    "stopFloatingOverlay" -> {
                        val intent = Intent(this, FloatingPlayerOverlayService::class.java).apply {
                            action = FloatingPlayerOverlayService.ACTION_STOP
                        }
                        startService(intent)
                        result.success(true)
                    }

                    "updateFloatingOverlay" -> {
                        FloatingPlayerOverlayService.instance?.updateState(
                            title = call.argument<String>("title") ?: "SoundFlow",
                            artist = call.argument<String>("artist") ?: "",
                            isPlaying = call.argument<Boolean>("isPlaying") ?: false,
                            progress = call.argument<Int>("progress") ?: 0,
                            style = call.argument<String>("style"),
                            loopBadge = call.argument<String>("loopBadge")
                        )
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun downloadRangeNative(
        trackId: String,
        urlStr: String,
        outputPath: String,
        headers: Map<String, String>
    ): Long {
        val target = File(outputPath)
        target.parentFile?.mkdirs()
        val partFile = File("$outputPath.part")
        if (partFile.exists()) partFile.delete()

        val chunkSize = 1024L * 1024L
        var offset = 0L
        var totalSize = -1L

        try {
            FileOutputStream(partFile).use { fos ->
                while (true) {
                    val endByte = if (totalSize > 0) {
                        minOf(offset + chunkSize - 1, totalSize - 1)
                    } else {
                        offset + chunkSize - 1
                    }
                    val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
                        connectTimeout = 10000
                        readTimeout = 15000
                        instanceFollowRedirects = true
                        requestMethod = "GET"
                        headers.forEach { (k, v) -> setRequestProperty(k, v) }
                        if (!headers.containsKey("User-Agent")) {
                            setRequestProperty(
                                "User-Agent",
                                "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip"
                            )
                        }
                        setRequestProperty("Range", "bytes=$offset-$endByte")
                    }

                    try {
                        val code = conn.responseCode
                        if (code != HttpURLConnection.HTTP_OK && code != HttpURLConnection.HTTP_PARTIAL) {
                            throw RuntimeException("HTTP $code")
                        }

                        if (totalSize < 0) {
                            val contentRange = conn.getHeaderField("Content-Range")
                            if (contentRange != null && contentRange.contains("/")) {
                                totalSize = contentRange.substringAfterLast("/").trim().toLongOrNull() ?: -1L
                            }
                            if (totalSize < 0 && conn.contentLengthLong > 0 && code == HttpURLConnection.HTTP_OK) {
                                totalSize = conn.contentLengthLong
                            }
                        }

                        var chunkBytesRead = 0L
                        conn.inputStream.use { input ->
                            val buffer = ByteArray(65536)
                            while (true) {
                                val n = input.read(buffer)
                                if (n <= 0) break
                                fos.write(buffer, 0, n)
                                chunkBytesRead += n
                            }
                        }

                        offset += chunkBytesRead
                        if (totalSize > 0 && trackId.isNotEmpty()) {
                            val progress = (offset.toDouble() / totalSize.toDouble()).coerceIn(0.05, 1.0)
                            emitProgress(trackId, "downloading", progress)
                        }

                        if (code == HttpURLConnection.HTTP_OK) {
                            break
                        }
                        if (chunkBytesRead == 0L || (totalSize > 0 && offset >= totalSize)) {
                            break
                        }
                    } finally {
                        conn.disconnect()
                    }
                }
                fos.flush()
            }
        } catch (t: Throwable) {
            if (partFile.exists()) partFile.delete()
            throw t
        }

        if (partFile.length() <= 0L) {
            partFile.delete()
            throw RuntimeException("Downloaded 0 bytes")
        }
        if (target.exists()) target.delete()
        if (!partFile.renameTo(target)) {
            partFile.copyTo(target, overwrite = true)
            partFile.delete()
        }
        return target.length()
    }

    private fun importLocalUri(uri: Uri): Map<String, Any?>? {
        var displayName = "Local Track"
        contentResolver.query(uri, null, null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) {
                    cursor.getString(idx)?.let { displayName = it }
                }
            }
        }

        val dotIdx = displayName.lastIndexOf('.')
        val ext = if (dotIdx > 0 && dotIdx < displayName.length - 1) {
            displayName.substring(dotIdx + 1).lowercase()
        } else {
            "m4a"
        }
        val cleanTitle = if (dotIdx > 0) displayName.substring(0, dotIdx) else displayName

        val id = UUID.randomUUID().toString()
        val cacheRoot = File(filesDir, "soundflow_cache")
        val audioDir = File(cacheRoot, "audio").apply { mkdirs() }
        val coversDir = File(cacheRoot, "covers").apply { mkdirs() }

        val targetAudio = File(audioDir, "$id.$ext")
        contentResolver.openInputStream(uri)?.use { input ->
            FileOutputStream(targetAudio).use { output ->
                input.copyTo(output, 16384)
            }
        } ?: return null

        var title = cleanTitle
        var artist = ""
        var durationMs = 0L
        var artworkPath: String? = null

        val mmr = MediaMetadataRetriever()
        try {
            mmr.setDataSource(targetAudio.absolutePath)
            mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE)
                ?.takeIf { it.isNotBlank() }?.let { title = it.trim() }
            mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST)
                ?.takeIf { it.isNotBlank() }?.let { artist = it.trim() }
            mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull()?.let { durationMs = it }

            val artBytes = mmr.embeddedPicture
            if (artBytes != null && artBytes.isNotEmpty()) {
                val coverFile = File(coversDir, "$id.jpg")
                coverFile.writeBytes(artBytes)
                artworkPath = coverFile.absolutePath
            } else {
                val frame = mmr.getFrameAtTime(1_000_000L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                if (frame != null) {
                    val coverFile = File(coversDir, "$id.jpg")
                    FileOutputStream(coverFile).use { out ->
                        frame.compress(Bitmap.CompressFormat.JPEG, 85, out)
                    }
                    frame.recycle()
                    artworkPath = coverFile.absolutePath
                }
            }
        } catch (_: Throwable) {
        } finally {
            try {
                mmr.release()
            } catch (_: Throwable) {
            }
        }

        return mapOf(
            "id" to id,
            "path" to targetAudio.absolutePath,
            "title" to title,
            "artist" to artist,
            "durationMs" to durationMs,
            "fileSizeBytes" to targetAudio.length(),
            "artworkPath" to artworkPath,
            "ext" to ext,
        )
    }

    private fun buildBaseYtdlpRequest(
        url: String,
        formatExpr: String,
        playerClients: String? = null
    ): YoutubeDLRequest {
        return YoutubeDLRequest(url).apply {
            addOption("--force-ipv4")
            addOption("--no-check-certificates")
            addOption("--no-check-formats")
            addOption("--no-playlist")
            addOption("--no-warnings")
            addOption("--concurrent-fragments", "4")
            addOption("--retries", "2")
            addOption("--fragment-retries", "2")
            addOption("--socket-timeout", "15")
            addOption("-f", formatExpr)
            if (playerClients != null) {
                addOption(
                    "--extractor-args",
                    "youtube:player_client=$playerClients;player_skip=webpage,configs"
                )
            }
        }
    }

    private fun executeYtdlpWithWatchdog(
        request: YoutubeDLRequest,
        processId: String,
        timeoutMs: Long,
        callback: ((Float, Long, String) -> Unit)? = null
    ): String {
        var timedOut = false
        val watchdog = Runnable {
            timedOut = true
            try {
                YoutubeDL.getInstance().destroyProcessById(processId)
            } catch (_: Throwable) {
            }
        }
        mainHandler.postDelayed(watchdog, timeoutMs)
        try {
            val response = if (callback != null) {
                YoutubeDL.getInstance().execute(request, processId, callback)
            } else {
                YoutubeDL.getInstance().execute(request, processId, null)
            }
            if (timedOut) {
                throw RuntimeException("Timeout after ${timeoutMs / 1000}s")
            }
            return response.out
        } finally {
            mainHandler.removeCallbacks(watchdog)
        }
    }

    private fun extractWithClientFallback(url: String, formatExpr: String): String {
        val clients = listOf("visionos", null, "mediaconnect")
        val errors = mutableListOf<String>()
        for (client in clients) {
            val processId = "ext_${System.currentTimeMillis()}"
            try {
                val req = buildBaseYtdlpRequest(url, formatExpr, client).apply {
                    addOption("-J")
                }
                val out = executeYtdlpWithWatchdog(req, processId, 15_000L)
                if (out.isNotBlank()) return out
            } catch (t: Throwable) {
                try {
                    YoutubeDL.getInstance().destroyProcessById(processId)
                } catch (_: Throwable) {}
                errors.add("${client ?: "default"}: ${t.message ?: t.javaClass.simpleName}")
            }
        }
        throw RuntimeException(errors.joinToString(" | "))
    }

    private suspend fun downloadWithClientFallback(
        trackId: String,
        url: String,
        audioDir: File,
        formatExpr: String
    ): String {
        val clients = listOf("visionos", null, "mediaconnect")
        val errors = mutableListOf<String>()
        val template = File(audioDir, "$trackId.%(ext)s").absolutePath

        for (client in clients) {
            cleanupBrokenByPrefix(audioDir, trackId)
            val processId = "dl_${trackId}_${System.currentTimeMillis()}"
            emitProgress(trackId, "extracting", 0.0)
            try {
                val downloadedFile = withContext(Dispatchers.IO) {
                    val req = buildBaseYtdlpRequest(url, formatExpr, client).apply {
                        addOption("--no-part")
                        addOption("--force-overwrites")
                        addOption("--newline")
                        addOption("-o", template)
                    }
                    executeYtdlpWithWatchdog(req, processId, 45_000L) { progress, _, _ ->
                        if (progress >= 0f) {
                            val normalized = (progress.toDouble() / 100.0).coerceIn(0.0, 1.0)
                            emitProgress(trackId, "downloading", normalized)
                        }
                    }
                    findDownloadedFile(audioDir, trackId)
                        ?: throw RuntimeException("Output file missing after yt-dlp")
                }
                emitProgress(trackId, "done", 1.0)
                return downloadedFile.absolutePath
            } catch (t: Throwable) {
                try {
                    YoutubeDL.getInstance().destroyProcessById(processId)
                } catch (_: Throwable) {}
                cleanupBrokenByPrefix(audioDir, trackId)
                errors.add("${client ?: "default"}: ${t.message ?: t.javaClass.simpleName}")
            }
        }
        throw RuntimeException(errors.joinToString(" | "))
    }

    private fun emitVoiceEvent(payload: Map<String, Any?>) {
        mainHandler.post {
            voiceEventSink?.success(payload)
        }
    }

    private fun startVoiceInternal(localeTag: String) {
        mainHandler.post {
            stopVoiceInternal()
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(
                    RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                    RecognizerIntent.LANGUAGE_MODEL_FREE_FORM
                )
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, localeTag)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, localeTag)
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3)
            }

            if (SpeechRecognizer.isRecognitionAvailable(this)) {
                try {
                    val sr = SpeechRecognizer.createSpeechRecognizer(this)
                    speechRecognizer = sr
                    sr.setRecognitionListener(object : RecognitionListener {
                        override fun onReadyForSpeech(params: Bundle?) {
                            emitVoiceEvent(mapOf("type" to "ready"))
                        }

                        override fun onBeginningOfSpeech() {}

                        override fun onRmsChanged(rmsdB: Float) {
                            val normalized = ((rmsdB + 2f) / 12f).coerceIn(0.05f, 1.0f).toDouble()
                            emitVoiceEvent(mapOf("type" to "rms", "level" to normalized))
                        }

                        override fun onBufferReceived(buffer: ByteArray?) {}

                        override fun onEndOfSpeech() {
                            emitVoiceEvent(mapOf("type" to "processing"))
                        }

                        override fun onError(error: Int) {
                            val code = when (error) {
                                SpeechRecognizer.ERROR_AUDIO -> "audio_error"
                                SpeechRecognizer.ERROR_NETWORK,
                                SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "network_error"
                                SpeechRecognizer.ERROR_NO_MATCH,
                                SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "no_match"
                                SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permission_denied"
                                else -> "error_$error"
                            }
                            stopVoiceInternal()
                            emitVoiceEvent(mapOf("type" to "error", "message" to code))
                        }

                        override fun onResults(results: Bundle?) {
                            val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                            val best = matches?.firstOrNull()?.trim().orEmpty()
                            stopVoiceInternal()
                            if (best.isNotEmpty()) {
                                emitVoiceEvent(mapOf("type" to "result", "text" to best))
                            } else {
                                emitVoiceEvent(mapOf("type" to "error", "message" to "no_match"))
                            }
                        }

                        override fun onPartialResults(partialResults: Bundle?) {
                            val matches = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                            val partial = matches?.firstOrNull()?.trim().orEmpty()
                            if (partial.isNotEmpty()) {
                                emitVoiceEvent(mapOf("type" to "partial", "text" to partial))
                            }
                        }

                        override fun onEvent(eventType: Int, params: Bundle?) {}
                    })
                    sr.startListening(intent)
                    return@post
                } catch (_: Throwable) {
                    stopVoiceInternal()
                }
            }

            // Fallback to system voice intent dialog if SpeechRecognizer service isn't directly bound
            try {
                @Suppress("DEPRECATION")
                startActivityForResult(intent, REQ_VOICE_INTENT)
            } catch (t: Throwable) {
                emitVoiceEvent(mapOf("type" to "error", "message" to "unavailable"))
            }
        }
    }

    private fun stopVoiceInternal() {
        try {
            speechRecognizer?.cancel()
            speechRecognizer?.destroy()
        } catch (_: Throwable) {
        }
        speechRecognizer = null
    }

    private fun emitProgress(trackId: String, stage: String, progress: Double) {
        if (trackId.isEmpty()) return
        mainHandler.post {
            downloadProgressSink?.success(
                mapOf(
                    "trackId" to trackId,
                    "stage" to stage,
                    "progress" to progress
                )
            )
        }
    }

    private fun findDownloadedFile(audioDir: File, trackId: String): File? {
        return audioDir.listFiles()?.firstOrNull { file ->
            file.isFile &&
                file.name.startsWith("$trackId.") &&
                !file.name.endsWith(".part") &&
                file.length() > 0L
        }
    }

    private fun cleanupBrokenByPrefix(audioDir: File, trackId: String) {
        try {
            audioDir.listFiles()?.forEach { file ->
                if (file.name.startsWith("$trackId.")) {
                    file.delete()
                }
            }
        } catch (_: Throwable) {
        }
    }

    private suspend fun updateYoutubeDlInternal(): Map<String, Any?> {
        return withContext(Dispatchers.IO) {
            try {
                val status = try {
                    YoutubeDL.getInstance().updateYoutubeDL(
                        applicationContext,
                        YoutubeDL.UpdateChannel._NIGHTLY
                    )
                } catch (_: Throwable) {
                    YoutubeDL.getInstance().updateYoutubeDL(
                        applicationContext,
                        YoutubeDL.UpdateChannel._STABLE
                    )
                }
                mapOf(
                    "success" to true,
                    "status" to (status?.name ?: "DONE")
                )
            } catch (t: Throwable) {
                mapOf(
                    "success" to false,
                    "status" to (t.message ?: t.toString())
                )
            }
        }
    }

    private suspend fun ensureYoutubeDlInitialized(): Boolean {
        if (ytdlpReady) return true
        return initMutex.withLock {
            if (ytdlpReady) return@withLock true
            try {
                withContext(Dispatchers.IO) {
                    YoutubeDL.getInstance().init(applicationContext)
                }
                ytdlpReady = true
                ytdlpInitError = null
                true
            } catch (t: Throwable) {
                ytdlpInitError = t.message ?: t.toString()
                false
            }
        }
    }

    private fun extractSharedText(intent: Intent?): String? {
        return try {
            if (intent != null && Intent.ACTION_SEND == intent.action && intent.type == "text/plain") {
                intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
            } else {
                null
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun requestNotificationPermissionIfNeeded() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val granted = ContextCompat.checkSelfPermission(
                    this,
                    Manifest.permission.POST_NOTIFICATIONS
                ) == PackageManager.PERMISSION_GRANTED
                if (!granted) {
                    ActivityCompat.requestPermissions(
                        this,
                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                        REQ_POST_NOTIFICATIONS
                    )
                }
            }
        } catch (_: Throwable) {
        }
    }
}
