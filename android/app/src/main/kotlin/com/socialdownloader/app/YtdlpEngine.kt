package com.socialdownloader.app

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.EventChannel
import java.io.File
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArraySet
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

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
    private const val RECOVERY_UPDATE_COOLDOWN_MS = 10L * 60L * 1000L
    private const val RESOLVED_URL_CACHE_TTL_MS = 10L * 60L * 1000L
    private const val RESOLVED_URL_CACHE_MAX_ENTRIES = 64
    private const val CONCURRENT_FRAGMENTS = 4
    private const val REDIRECT_TIMEOUT_MS = 8_000
    private const val MOBILE_BROWSER_USER_AGENT =
        "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36"

    private data class CachedResolvedUrl(
        val resolvedUrl: String,
        val expiresAtMs: Long,
    )

    @Volatile
    private var initialized = false
    private val initLock = Any()
    private val updateLock = Any()
    private val updateInProgress = AtomicBoolean(false)
    private val resolvedUrlCache = ConcurrentHashMap<String, CachedResolvedUrl>()
    private val backgroundUpdateExecutor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "baixaai-ytdlp-bg-update").apply { isDaemon = true }
    }
    private const val MP4_EPOCH_OFFSET_SECONDS = 2_082_844_800L
    private const val FFMPEG_REMUX_TIMEOUT_SECONDS = 25L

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
            updateInProgress.set(true)
            try {
                val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val now = System.currentTimeMillis()
                prefs.edit().putLong(KEY_LAST_UPDATE_ATTEMPT_MS, now).apply()

                val status = runCatching {
                    YoutubeDL.getInstance().updateYoutubeDL(
                        appContext,
                        YoutubeDL.UpdateChannel.NIGHTLY,
                    )
                }.getOrElse { nightlyError ->
                    Log.w(TAG, "Canal NIGHTLY falhou; tentando STABLE.", nightlyError)
                    YoutubeDL.getInstance().updateYoutubeDL(
                        appContext,
                        YoutubeDL.UpdateChannel.STABLE,
                    )
                }
                prefs.edit().putLong(KEY_LAST_UPDATE_SUCCESS_MS, System.currentTimeMillis()).apply()
                return status?.name ?: "ALREADY_UP_TO_DATE"
            } finally {
                updateInProgress.set(false)
            }
        }
    }

    fun ensureUpdatedIfNeeded(context: Context): String {
        if (updateInProgress.get()) {
            return "SKIPPED"
        }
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

        if (!updateInProgress.compareAndSet(false, true)) {
            return "SKIPPED"
        }
        return try {
            runCatching {
                update(appContext)
            }.getOrElse { error ->
                Log.w(TAG, "Falha ao atualizar yt-dlp automaticamente; usando versão local.", error)
                "FAILED"
            }
        } finally {
            updateInProgress.set(false)
        }
    }

    fun triggerBackgroundUpdateIfNeeded(context: Context) {
        if (updateInProgress.get()) return
        val appContext = context.applicationContext
        val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val lastSuccess = prefs.getLong(KEY_LAST_UPDATE_SUCCESS_MS, 0L)
        if (lastSuccess > 0L && now - lastSuccess < UPDATE_SUCCESS_INTERVAL_MS) {
            return
        }
        val lastAttempt = prefs.getLong(KEY_LAST_UPDATE_ATTEMPT_MS, 0L)
        if (lastAttempt > 0L && now - lastAttempt < UPDATE_RETRY_INTERVAL_MS) {
            return
        }
        backgroundUpdateExecutor.execute {
            runCatching { ensureUpdatedIfNeeded(appContext) }
        }
    }

    fun fetchVideoInfo(
        context: Context,
        url: String,
    ): VideoInfoResult {
        ensureInitialized(context)

        val effectiveUrl = resolveEffectiveUrl(url)
        val request = YoutubeDLRequest(effectiveUrl).apply {
            addOption("--no-playlist")
            addOption("--socket-timeout", "20")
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
        triggerBackgroundUpdateIfNeeded(context)

        val workDir = File(context.cacheDir, "ytdlp/$id").apply {
            if (exists()) deleteRecursively()
            mkdirs()
        }

        val isAudio = format.equals("audio", ignoreCase = true) ||
            format.equals("mp3", ignoreCase = true)
        val startedCreationTimeUtc = formatFfmpegUtc(System.currentTimeMillis())
        val effectiveUrl = resolveEffectiveUrl(url)

        val request = buildDownloadRequest(
            targetUrl = effectiveUrl,
            workDir = workDir,
            isAudio = isAudio,
            maxHeight = maxHeight,
            startedCreationTimeUtc = startedCreationTimeUtc,
            useMobileUserAgent = false,
        )

        try {
            YoutubeDL.getInstance().execute(request, id) { progress, etaInSeconds, line ->
                onProgress(progress, etaInSeconds, line)
            }
        } catch (firstError: Throwable) {
            if (!shouldRetryWithExtractorRecovery(firstError)) {
                throw firstError
            }

            Log.w(
                TAG,
                "Falha de extrator/link ($effectiveUrl); tentando recuperação automática.",
                firstError,
            )

            forceUpdateForRecovery(context)
            workDir.listFiles()?.forEach { it.deleteRecursively() }

            val fallbackUrl = buildRecoveryFallbackUrl(
                originalUrl = url,
                effectiveUrl = effectiveUrl,
            )
            val isTikTok = isTikTokUrl(fallbackUrl) || isTikTokUrl(effectiveUrl)
            val retryRequest = buildDownloadRequest(
                targetUrl = fallbackUrl,
                workDir = workDir,
                isAudio = isAudio,
                maxHeight = maxHeight,
                startedCreationTimeUtc = startedCreationTimeUtc,
                useMobileUserAgent = isTikTok,
            )

            YoutubeDL.getInstance().execute(retryRequest, id) { progress, etaInSeconds, line ->
                onProgress(progress, etaInSeconds, line)
            }
        }

        val outputFile = workDir.listFiles()
            ?.filter { it.isFile && !it.name.endsWith(".part") && !it.name.endsWith(".ytdl") }
            ?.maxByOrNull { it.length() }
            ?: throw IllegalStateException("Nenhum arquivo de mídia gerado pelo yt-dlp.")

        val completedAtMs = System.currentTimeMillis()
        val finalFile = if (!isAudio) {
            refreshVideoMetadataTimestamp(
                context = context,
                videoFile = outputFile,
                timestampMs = completedAtMs,
            )
        } else {
            outputFile.setLastModified(completedAtMs)
            outputFile
        }

        val cleanTitle = finalFile.nameWithoutExtension
            .replace('_', ' ')
            .trim()
            .ifEmpty { finalFile.name }

        return DownloadResult(file = finalFile, title = cleanTitle)
    }

    fun cancel(id: String) {
        YoutubeDL.getInstance().destroyProcessById(id)
    }

    private fun buildDownloadRequest(
        targetUrl: String,
        workDir: File,
        isAudio: Boolean,
        maxHeight: Int?,
        startedCreationTimeUtc: String,
        useMobileUserAgent: Boolean,
    ): YoutubeDLRequest {
        return YoutubeDLRequest(targetUrl).apply {
            addOption("--no-playlist")
            addOption("--no-mtime")
            addOption("--restrict-filenames")
            addOption("--socket-timeout", "25")
            addOption("--retries", "3")
            addOption("--concurrent-fragments", CONCURRENT_FRAGMENTS.toString())
            if (useMobileUserAgent) {
                addOption("--user-agent", MOBILE_BROWSER_USER_AGENT)
            }
            addOption("-o", "${workDir.absolutePath}/%(title).80s [%(id)s].%(ext)s")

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
                addOption(
                    "--postprocessor-args",
                    "Merger+ffmpeg_o:-metadata creation_time=$startedCreationTimeUtc",
                )
            }
        }
    }

    private fun forceUpdateForRecovery(context: Context) {
        if (updateInProgress.get()) return
        val appContext = context.applicationContext
        val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val lastAttempt = prefs.getLong(KEY_LAST_UPDATE_ATTEMPT_MS, 0L)
        if (lastAttempt > 0L && now - lastAttempt < RECOVERY_UPDATE_COOLDOWN_MS) {
            return
        }
        runCatching {
            update(appContext)
        }.onFailure { error ->
            Log.w(TAG, "Atualização de recuperação do yt-dlp falhou.", error)
        }
    }

    private fun shouldRetryWithExtractorRecovery(error: Throwable): Boolean {
        val text = (error.localizedMessage ?: error.message ?: "").lowercase(Locale.US)
        if (text.isEmpty()) return false
        return text.contains("unsupported url") ||
            text.contains("unable to extract") ||
            text.contains("no video formats found") ||
            text.contains("no formats found") ||
            text.contains("extractorerror") ||
            text.contains("http error 403")
    }

    private fun isTikTokUrl(url: String): Boolean {
        val host = runCatching { Uri.parse(url).host?.lowercase(Locale.US) }.getOrNull().orEmpty()
        return host == "tiktok.com" || host.endsWith(".tiktok.com")
    }

    private fun isTikTokShortUrl(url: String): Boolean {
        val uri = runCatching { Uri.parse(url) }.getOrNull() ?: return false
        val host = uri.host?.lowercase(Locale.US).orEmpty()
        val path = uri.path?.lowercase(Locale.US).orEmpty()
        return host == "vm.tiktok.com" ||
            host == "vt.tiktok.com" ||
            host == "lite.tiktok.com" ||
            ((host == "tiktok.com" || host == "www.tiktok.com" || host == "m.tiktok.com") &&
                path.startsWith("/t/"))
    }

    private fun resolveEffectiveUrl(rawUrl: String): String {
        val sanitized = UrlSanitizer.sanitize(rawUrl) ?: rawUrl
        if (!isTikTokShortUrl(sanitized)) {
            return sanitized
        }

        val now = System.currentTimeMillis()
        val cached = resolvedUrlCache[sanitized]
        if (cached != null && cached.expiresAtMs > now) {
            return cached.resolvedUrl
        }

        val resolvedResult = runCatching {
            var currentUrl = sanitized
            var redirects = 0
            while (redirects < 5) {
                val connection = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                    instanceFollowRedirects = false
                    requestMethod = "GET"
                    connectTimeout = REDIRECT_TIMEOUT_MS
                    readTimeout = REDIRECT_TIMEOUT_MS
                    setRequestProperty("User-Agent", MOBILE_BROWSER_USER_AGENT)
                    setRequestProperty("Accept", "text/html,application/xhtml+xml,*/*;q=0.8")
                    setRequestProperty("Range", "bytes=0-0")
                }
                try {
                    val code = connection.responseCode
                    if (code in 300..399) {
                        val location = connection.getHeaderField("Location")?.trim()
                        if (location.isNullOrEmpty()) break
                        val resolved = URL(URL(currentUrl), location).toString()
                        currentUrl = resolved
                        redirects++
                    } else {
                        break
                    }
                } finally {
                    connection.disconnect()
                }
            }

            val resolvedUri = Uri.parse(currentUrl)
            val resolvedHost = resolvedUri.host?.lowercase(Locale.US).orEmpty()
            val resolvedPath = resolvedUri.path?.lowercase(Locale.US).orEmpty()
            val isValidTikTokTarget =
                (resolvedHost == "tiktok.com" || resolvedHost.endsWith(".tiktok.com")) &&
                    !resolvedPath.startsWith("/login") &&
                    (resolvedPath.contains("/video/") ||
                        resolvedPath.contains("/photo/") ||
                        resolvedPath.contains("/@"))

            if (isValidTikTokTarget) {
                UrlSanitizer.sanitize(currentUrl) ?: currentUrl
            } else {
                sanitized
            }
        }.getOrElse { error ->
            Log.w(TAG, "Não foi possível expandir link curto do TikTok; usando URL original.", error)
            sanitized
        }

        if (resolvedResult != sanitized) {
            if (resolvedUrlCache.size >= RESOLVED_URL_CACHE_MAX_ENTRIES) {
                resolvedUrlCache.entries.removeIf { it.value.expiresAtMs <= now }
                if (resolvedUrlCache.size >= RESOLVED_URL_CACHE_MAX_ENTRIES) {
                    resolvedUrlCache.clear()
                }
            }
            resolvedUrlCache[sanitized] = CachedResolvedUrl(
                resolvedUrl = resolvedResult,
                expiresAtMs = now + RESOLVED_URL_CACHE_TTL_MS,
            )
        }
        return resolvedResult
    }

    private fun buildRecoveryFallbackUrl(
        originalUrl: String,
        effectiveUrl: String,
    ): String {
        if (isTikTokUrl(effectiveUrl) && effectiveUrl.contains("/photo/", ignoreCase = true)) {
            return effectiveUrl.replaceFirst("/photo/", "/video/", ignoreCase = true)
        }
        return effectiveUrl
    }

    private fun formatFfmpegUtc(millis: Long): String {
        val sdf = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply {
            timeZone = TimeZone.getTimeZone("UTC")
        }
        return sdf.format(Date(millis))
    }

    /**
     * Atualiza o metadado interno `creation_time` do vídeo para a data/hora do download,
     * garantindo que Galeria e WhatsApp exibam o vídeo no topo.
     * Para MP4/M4V/MOV tenta primeiro patch in-place nos átomos (`mvhd`/`tkhd`/`mdhd`),
     * evitando reescrever o arquivo inteiro em disco; só recorre ao remux via FFmpeg como fallback
     * ou para containers não-MP4 (MKV/WebM).
     */
    private fun refreshVideoMetadataTimestamp(
        context: Context,
        videoFile: File,
        timestampMs: Long,
    ): File {
        val ext = videoFile.extension.lowercase(Locale.US)
        val isMp4Family = ext in setOf("mp4", "m4v", "mov")
        val isRemuxableVideo = isMp4Family || ext in setOf("mkv", "webm")
        if (!isRemuxableVideo || !videoFile.exists()) {
            videoFile.setLastModified(timestampMs)
            return videoFile
        }

        if (isMp4Family) {
            val patchedInPlace = runCatching {
                patchMp4CreationTimeInPlace(videoFile, timestampMs)
            }.getOrElse { error ->
                Log.w(TAG, "Patch MP4 in-place falhou; usando fallback FFmpeg.", error)
                false
            }
            if (patchedInPlace) {
                videoFile.setLastModified(timestampMs)
                return videoFile
            }
        }

        runCatching {
            remuxVideoCreationTimeWithFfmpeg(context, videoFile, timestampMs)
        }.onFailure { error ->
            Log.w(TAG, "Remux FFmpeg para atualizar data falhou.", error)
        }

        videoFile.setLastModified(timestampMs)
        return videoFile
    }

    private fun remuxVideoCreationTimeWithFfmpeg(
        context: Context,
        videoFile: File,
        timestampMs: Long,
    ): Boolean {
        val appContext = context.applicationContext
        val nativeLibDir = appContext.applicationInfo.nativeLibraryDir
        val ffmpegBinary = File(nativeLibDir, "libffmpeg.so")
        if (!ffmpegBinary.exists() || !ffmpegBinary.canExecute()) {
            return false
        }

        val tempOutput = File(
            videoFile.parentFile,
            "${videoFile.nameWithoutExtension}.tsfix.${videoFile.extension}",
        )
        if (tempOutput.exists()) tempOutput.delete()

        val creationTimeUtc = formatFfmpegUtc(timestampMs)
        val args = mutableListOf(
            ffmpegBinary.absolutePath,
            "-y",
            "-i",
            videoFile.absolutePath,
            "-map",
            "0",
            "-c",
            "copy",
            "-map_metadata",
            "-1",
            "-metadata",
            "creation_time=$creationTimeUtc",
        )
        val ext = videoFile.extension.lowercase(Locale.US)
        if (ext == "mp4" || ext == "m4v" || ext == "mov") {
            args.add("-movflags")
            args.add("+faststart")
        }
        args.add(tempOutput.absolutePath)

        val processBuilder = ProcessBuilder(args).apply {
            redirectErrorStream(true)
            val ffmpegPkgLib = File(
                appContext.noBackupFilesDir,
                "youtubedl-android/packages/ffmpeg/usr/lib",
            )
            val libPaths = listOfNotNull(
                nativeLibDir,
                ffmpegPkgLib.takeIf { it.exists() }?.absolutePath,
                environment()["LD_LIBRARY_PATH"]?.takeIf { it.isNotBlank() },
            ).joinToString(":")
            if (libPaths.isNotBlank()) {
                environment()["LD_LIBRARY_PATH"] = libPaths
            }
        }

        val process = processBuilder.start()
        try {
            // Drena a saída para evitar bloqueio do buffer do subprocesso.
            val drainThread = Thread {
                runCatching { process.inputStream.bufferedReader().use { it.readText() } }
            }.apply { isDaemon = true; start() }

            val finished = process.waitFor(FFMPEG_REMUX_TIMEOUT_SECONDS, TimeUnit.SECONDS)
            if (!finished) {
                process.destroyForcibly()
                tempOutput.delete()
                return false
            }
            runCatching { drainThread.join(1000L) }

            val exitCode = process.exitValue()
            if (exitCode != 0 || !tempOutput.exists() || tempOutput.length() <= 0L) {
                tempOutput.delete()
                return false
            }

            if (!videoFile.delete()) {
                tempOutput.copyTo(videoFile, overwrite = true)
                tempOutput.delete()
            } else if (!tempOutput.renameTo(videoFile)) {
                tempOutput.copyTo(videoFile, overwrite = true)
                tempOutput.delete()
            }
            return true
        } catch (t: Throwable) {
            runCatching { process.destroyForcibly() }
            tempOutput.delete()
            throw t
        }
    }

    private fun patchMp4CreationTimeInPlace(file: File, timestampMs: Long): Boolean {
        val mp4EpochSec = (timestampMs / 1000L) + MP4_EPOCH_OFFSET_SECONDS
        RandomAccessFile(file, "rw").use { raf ->
            return patchMp4Boxes(raf, 0L, raf.length(), mp4EpochSec) > 0
        }
    }

    private fun patchMp4Boxes(
        raf: RandomAccessFile,
        start: Long,
        end: Long,
        mp4EpochSec: Long,
    ): Int {
        var patchedCount = 0
        var pos = start
        val typeBytes = ByteArray(4)
        while (pos + 8L <= end) {
            raf.seek(pos)
            val rawSize = raf.readInt().toLong() and 0xFFFFFFFFL
            raf.readFully(typeBytes)
            val boxType = String(typeBytes, Charsets.US_ASCII)

            var headerSize = 8L
            val boxSize = when (rawSize) {
                0L -> end - pos
                1L -> {
                    if (pos + 16L > end) return patchedCount
                    headerSize = 16L
                    raf.readLong()
                }
                else -> rawSize
            }

            if (boxSize < headerSize || pos + boxSize > end) {
                return patchedCount
            }

            val payloadStart = pos + headerSize
            val payloadEnd = pos + boxSize
            val payloadSize = payloadEnd - payloadStart

            when (boxType) {
                "moov", "trak", "mdia" -> {
                    patchedCount += patchMp4Boxes(raf, payloadStart, payloadEnd, mp4EpochSec)
                }
                "mvhd", "tkhd", "mdhd" -> {
                    if (payloadSize >= 12L) {
                        raf.seek(payloadStart)
                        val version = raf.readUnsignedByte()
                        if (version == 0 && payloadSize >= 12L) {
                            raf.seek(payloadStart + 4L)
                            raf.writeInt(mp4EpochSec.toInt())
                            raf.writeInt(mp4EpochSec.toInt())
                            patchedCount++
                        } else if (version == 1 && payloadSize >= 20L) {
                            raf.seek(payloadStart + 4L)
                            raf.writeLong(mp4EpochSec)
                            raf.writeLong(mp4EpochSec)
                            patchedCount++
                        }
                    }
                }
            }

            pos = payloadEnd
        }
        return patchedCount
    }
}
