package com.socialdownloader.app

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.EventChannel
import java.io.File
import java.util.concurrent.CopyOnWriteArraySet

object DownloadEventBus {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val listeners = CopyOnWriteArraySet<(Map<String, Any?>) -> Unit>()

    @Volatile
    var eventSink: EventChannel.EventSink? = null

    fun addListener(listener: (Map<String, Any?>) -> Unit) {
        listeners.add(listener)
    }

    fun removeListener(listener: (Map<String, Any?>) -> Unit) {
        listeners.remove(listener)
    }

    fun emit(payload: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(payload)
            listeners.forEach { listener ->
                runCatching { listener(payload) }
            }
        }
    }
}

object YtdlpEngine {
    private const val TAG = "YtdlpEngine"
    private const val PREFS_NAME = "baixa_ai_ytdlp_prefs"
    private const val KEY_LAST_UPDATE_SUCCESS_MS = "last_ytdlp_update_success_ms"
    private const val KEY_LAST_UPDATE_ATTEMPT_MS = "last_ytdlp_update_attempt_ms"
    private const val UPDATE_SUCCESS_INTERVAL_MS = 24L * 60L * 60L * 1000L
    private const val UPDATE_RETRY_INTERVAL_MS = 60L * 60L * 1000L

    @Volatile
    private var initialized = false
    private val initLock = Any()
    private val updateLock = Any()

    data class DownloadResult(
        val file: File,
        val title: String,
    )

    data class VideoResolutionOption(
        val height: Int,
        val estimatedBytes: Long?,
    ) {
        fun toMap(): Map<String, Any?> = mapOf(
            "height" to height,
            "estimatedBytes" to estimatedBytes,
        )
    }

    data class VideoInfoResult(
        val title: String,
        val thumbnailUrl: String?,
        val durationSeconds: Int,
        val resolutions: List<VideoResolutionOption>,
    ) {
        fun toMap(): Map<String, Any?> = mapOf(
            "title" to title,
            "thumbnailUrl" to thumbnailUrl,
            "durationSeconds" to durationSeconds,
            "resolutions" to resolutions.map { it.toMap() },
        )
    }

    fun ensureInitialized(context: Context) {
        if (initialized) return
        synchronized(initLock) {
            if (initialized) return
            val appContext = context.applicationContext
            YoutubeDL.getInstance().init(appContext)
            FFmpeg.getInstance().init(appContext)
            initialized = true
        }
    }

    fun update(context: Context): String {
        ensureInitialized(context)
        val appContext = context.applicationContext
        synchronized(updateLock) {
            val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val now = System.currentTimeMillis()
            prefs.edit().putLong(KEY_LAST_UPDATE_ATTEMPT_MS, now).apply()

            val status = YoutubeDL.getInstance().updateYoutubeDL(
                appContext,
                YoutubeDL.UpdateChannel.STABLE,
            )
            prefs.edit().putLong(KEY_LAST_UPDATE_SUCCESS_MS, System.currentTimeMillis()).apply()
            return status?.name ?: "ALREADY_UP_TO_DATE"
        }
    }

    fun ensureUpdatedIfNeeded(context: Context): String {
        val appContext = context.applicationContext
        val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val lastSuccess = prefs.getLong(KEY_LAST_UPDATE_SUCCESS_MS, 0L)
        if (lastSuccess > 0L && now - lastSuccess < UPDATE_SUCCESS_INTERVAL_MS) {
            return "SKIPPED"
        }
        val lastAttempt = prefs.getLong(KEY_LAST_UPDATE_ATTEMPT_MS, 0L)
        if (lastAttempt > 0L && now - lastAttempt < UPDATE_RETRY_INTERVAL_MS) {
            return "SKIPPED"
        }

        return runCatching {
            update(appContext)
        }.getOrElse { error ->
            Log.w(TAG, "Falha ao atualizar yt-dlp automaticamente; usando versão local.", error)
            "FAILED"
        }
    }

    fun fetchVideoInfo(
        context: Context,
        url: String,
    ): VideoInfoResult {
        ensureInitialized(context)

        val request = YoutubeDLRequest(url).apply {
            addOption("--no-playlist")
        }
        val info = YoutubeDL.getInstance().getInfo(request)
        val formats = info.formats.orEmpty()

        val bestAudioBytes = formats
            .asSequence()
            .filter { format ->
                val vcodec = format.vcodec
                val acodec = format.acodec
                (vcodec == null || vcodec.equals("none", ignoreCase = true)) &&
                    !acodec.isNullOrBlank() &&
                    !acodec.equals("none", ignoreCase = true)
            }
            .mapNotNull { format ->
                val exact = format.fileSize.toLong()
                val approx = format.fileSizeApproximate.toLong()
                when {
                    exact > 0L -> exact
                    approx > 0L -> approx
                    else -> null
                }
            }
            .maxOrNull() ?: 0L

        val resolutionMap = LinkedHashMap<Int, Pair<Boolean, Long?>>()

        for (format in formats) {
            val vcodec = format.vcodec
            if (vcodec != null && vcodec.equals("none", ignoreCase = true)) {
                continue
            }

            val width = format.width.toInt()
            val height = format.height.toInt()
            val effectiveRes = when {
                width > 0 && height > 0 -> minOf(width, height)
                height > 0 -> height
                else -> 0
            }
            if (effectiveRes <= 0) continue

            val exactBytes = format.fileSize.toLong()
            val approxBytes = format.fileSizeApproximate.toLong()
            val baseBytes = when {
                exactBytes > 0L -> exactBytes
                approxBytes > 0L -> approxBytes
                else -> null
            }

            val hasAudio = !format.acodec.isNullOrBlank() &&
                !format.acodec.equals("none", ignoreCase = true)
            val totalBytes = baseBytes?.let { bytes ->
                if (hasAudio || bestAudioBytes <= 0L) bytes else bytes + bestAudioBytes
            }
            val isMp4 = format.ext.equals("mp4", ignoreCase = true)

            val existing = resolutionMap[effectiveRes]
            if (existing == null) {
                resolutionMap[effectiveRes] = Pair(isMp4, totalBytes)
            } else {
                val (existingIsMp4, existingBytes) = existing
                val shouldReplace = when {
                    totalBytes != null && existingBytes == null -> true
                    totalBytes == null && existingBytes != null -> false
                    isMp4 && !existingIsMp4 -> true
                    !isMp4 && existingIsMp4 -> false
                    totalBytes != null && existingBytes != null && totalBytes > existingBytes -> true
                    else -> false
                }
                if (shouldReplace) {
                    resolutionMap[effectiveRes] = Pair(isMp4, totalBytes)
                }
            }
        }

        if (resolutionMap.isEmpty()) {
            val infoWidth = info.width.toInt()
            val infoHeight = info.height.toInt()
            val fallbackRes = when {
                infoWidth > 0 && infoHeight > 0 -> minOf(infoWidth, infoHeight)
                infoHeight > 0 -> infoHeight
                else -> 0
            }
            if (fallbackRes > 0) {
                val exact = info.fileSize.toLong()
                val approx = info.fileSizeApproximate.toLong()
                val bytes = when {
                    exact > 0L -> exact
                    approx > 0L -> approx
                    else -> null
                }
                resolutionMap[fallbackRes] = Pair(true, bytes)
            }
        }

        val resolutions = resolutionMap.entries
            .sortedByDescending { it.key }
            .map { (res, pair) ->
                VideoResolutionOption(
                    height = res,
                    estimatedBytes = pair.second,
                )
            }

        return VideoInfoResult(
            title = info.title?.trim().orEmpty(),
            thumbnailUrl = info.thumbnail?.trim()?.takeIf { it.isNotEmpty() },
            durationSeconds = info.duration.toInt().coerceAtLeast(0),
            resolutions = resolutions,
        )
    }

    fun download(
        context: Context,
        id: String,
        url: String,
        format: String,
        maxHeight: Int? = null,
        onProgress: (progress: Float, etaSeconds: Long, line: String) -> Unit,
    ): DownloadResult {
        ensureInitialized(context)
        ensureUpdatedIfNeeded(context)

        val workDir = File(context.cacheDir, "ytdlp/$id").apply {
            if (exists()) deleteRecursively()
            mkdirs()
        }

        val request = YoutubeDLRequest(url).apply {
            addOption("--no-playlist")
            addOption("--no-mtime")
            addOption("--restrict-filenames")
            addOption("-o", "${workDir.absolutePath}/%(title).80s [%(id)s].%(ext)s")

            val isAudio = format.equals("audio", ignoreCase = true) ||
                format.equals("mp3", ignoreCase = true)
            if (isAudio) {
                addOption("-x")
                addOption("--audio-format", "mp3")
                addOption("--audio-quality", "0")
            } else {
                if (maxHeight != null && maxHeight > 0) {
                    addOption("-S", "res:$maxHeight,ext:mp4:m4a")
                    addOption("-f", "bv*+ba/b")
                } else {
                    addOption("-f", "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/bv*+ba/b")
                }
                addOption("--merge-output-format", "mp4")
            }
        }

        YoutubeDL.getInstance().execute(request, id) { progress, etaInSeconds, line ->
            onProgress(progress, etaInSeconds, line)
        }

        val outputFile = workDir.listFiles()
            ?.filter { it.isFile && !it.name.endsWith(".part") && !it.name.endsWith(".ytdl") }
            ?.maxByOrNull { it.length() }
            ?: throw IllegalStateException("Nenhum arquivo de mídia gerado pelo yt-dlp.")

        val cleanTitle = outputFile.nameWithoutExtension
            .replace('_', ' ')
            .trim()
            .ifEmpty { outputFile.name }

        return DownloadResult(file = outputFile, title = cleanTitle)
    }

    fun cancel(id: String) {
        YoutubeDL.getInstance().destroyProcessById(id)
    }
}
