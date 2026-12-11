package com.socialdownloader.app

import android.content.Context
import android.os.Handler
import android.os.Looper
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
    @Volatile
    private var initialized = false
    private val initLock = Any()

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
        val status = YoutubeDL.getInstance().updateYoutubeDL(context.applicationContext)
        return status?.name ?: "ALREADY_UP_TO_DATE"
    }

    fun download(
        context: Context,
        id: String,
        url: String,
        format: String,
        onProgress: (progress: Float, etaSeconds: Long, line: String) -> Unit,
    ): DownloadResult {
        ensureInitialized(context)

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
