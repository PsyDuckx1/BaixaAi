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

object DownloadEventBus {
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    var eventSink: EventChannel.EventSink? = null

    fun emit(payload: Map<String, Any?>) {
        mainHandler.post {
            eventSink?.success(payload)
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

    fun download(
        context: Context,
        id: String,
        url: String,
        format: String,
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
                addOption("-f", "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/bv*+ba/b")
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
