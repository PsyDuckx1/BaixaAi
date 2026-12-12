package com.socialdownloader.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

class DownloadService : Service() {

    private val executor = Executors.newFixedThreadPool(2)
    private val activeDownloads = AtomicInteger(0)
    private lateinit var notificationManager: NotificationManager

    override fun onCreate() {
        super.onCreate()
        notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        createNotificationChannels()
        executor.execute {
            runCatching { TempMediaManager.cleanupExpired(applicationContext) }
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START_DOWNLOAD -> {
                val id = intent.getStringExtra(EXTRA_ID)
                val url = intent.getStringExtra(EXTRA_URL)
                val format = intent.getStringExtra(EXTRA_FORMAT) ?: "mp4"
                val platform = intent.getStringExtra(EXTRA_PLATFORM) ?: "Mídia"
                val shareOnly = intent.getBooleanExtra(EXTRA_SHARE_ONLY, false)
                val maxHeight = intent.getIntExtra(EXTRA_MAX_HEIGHT, -1).takeIf { it > 0 }

                startForegroundCompat(
                    buildProgressNotification(
                        title = "Baixando de $platform",
                        text = "Preparando download...",
                        progressPercent = 0,
                        indeterminate = true,
                    ),
                )

                if (id.isNullOrBlank() || url.isNullOrBlank()) {
                    if (activeDownloads.get() <= 0) {
                        stopForegroundCompat()
                        stopSelf()
                    }
                    return START_NOT_STICKY
                }

                activeDownloads.incrementAndGet()
                executor.execute {
                    handleDownload(
                        id = id,
                        url = url,
                        format = format,
                        platform = platform,
                        shareOnly = shareOnly,
                        maxHeight = maxHeight,
                    )
                }
            }

            ACTION_CANCEL_DOWNLOAD -> {
                val id = intent.getStringExtra(EXTRA_ID)
                if (!id.isNullOrBlank()) {
                    YtdlpEngine.cancel(id)
                }
            }
        }
        return START_NOT_STICKY
    }

    private fun startForegroundCompat(notification: Notification) {
        val serviceType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
        } else {
            0
        }
        ServiceCompat.startForeground(
            this,
            FOREGROUND_NOTIFICATION_ID,
            notification,
            serviceType,
        )
    }

    private fun stopForegroundCompat() {
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        executor.shutdownNow()
        super.onDestroy()
    }

    @Suppress("UNUSED_PARAMETER")
    private fun handleDownload(
        id: String,
        url: String,
        format: String,
        platform: String,
        shareOnly: Boolean,
        maxHeight: Int?,
    ) {
        var lastNotifiedAt = 0L
        var lastNotifiedPercent = -1

        val normalizedFormat = if (format.equals("audio", ignoreCase = true) ||
            format.equals("mp3", ignoreCase = true)
        ) {
            "audio"
        } else {
            "mp4"
        }

        try {
            DownloadHistoryStore.updateDownloadState(
                context = applicationContext,
                id = id,
                url = url,
                platform = platform,
                format = normalizedFormat,
                status = "downloading",
                progress = 0.0,
                shareOnly = shareOnly,
            )

            DownloadEventBus.emit(
                mapOf(
                    "id" to id,
                    "url" to url,
                    "platform" to platform,
                    "format" to normalizedFormat,
                    "status" to "downloading",
                    "progress" to 0.0,
                    "etaSeconds" to 0L,
                    "shareOnly" to shareOnly,
                ),
            )

            val result = YtdlpEngine.download(
                context = applicationContext,
                id = id,
                url = url,
                format = normalizedFormat,
                maxHeight = maxHeight,
            ) { progress, etaSeconds, _ ->
                val normalized = if (progress >= 0f) (progress / 100f).coerceIn(0f, 1f) else 0f
                val percent = (normalized * 100).toInt()

                DownloadEventBus.emit(
                    mapOf(
                        "id" to id,
                        "url" to url,
                        "platform" to platform,
                        "format" to normalizedFormat,
                        "status" to "downloading",
                        "progress" to normalized.toDouble(),
                        "etaSeconds" to etaSeconds,
                        "shareOnly" to shareOnly,
                    ),
                )

                val now = System.currentTimeMillis()
                if (now - lastNotifiedAt >= 450L || percent - lastNotifiedPercent >= 5) {
                    lastNotifiedAt = now
                    lastNotifiedPercent = percent
                    val etaText = if (etaSeconds > 0) " • ${etaSeconds}s restantes" else ""
                    notificationManager.notify(
                        FOREGROUND_NOTIFICATION_ID,
                        buildProgressNotification(
                            title = "Baixando de $platform",
                            text = if (progress >= 0f) "$percent%$etaText" else "Processando mídia...",
                            progressPercent = percent,
                            indeterminate = progress < 0f,
                        ),
                    )
                }
            }

            val workDir = result.file.parentFile
            val saved = if (shareOnly) {
                TempMediaManager.saveToTempCache(
                    context = applicationContext,
                    id = id,
                    sourceFile = result.file,
                )
            } else {
                val saveDirMode = AppSettingsStore.read(applicationContext).saveDirectoryMode
                TempMediaManager.saveToPublicStorage(
                    context = applicationContext,
                    sourceFile = result.file,
                    saveDirectoryMode = saveDirMode,
                )
            }
            workDir?.deleteRecursively()

            DownloadHistoryStore.updateDownloadState(
                context = applicationContext,
                id = id,
                url = url,
                platform = platform,
                format = normalizedFormat,
                status = "completed",
                progress = 1.0,
                title = result.title,
                filePath = saved.filePath,
                shareOnly = saved.shareOnly,
                expiresAt = saved.expiresAtIso,
            )

            DownloadEventBus.emit(
                mapOf(
                    "id" to id,
                    "url" to url,
                    "platform" to platform,
                    "format" to normalizedFormat,
                    "status" to "completed",
                    "progress" to 1.0,
                    "etaSeconds" to 0L,
                    "title" to result.title,
                    "filePath" to saved.filePath,
                    "contentUri" to saved.contentUri?.toString(),
                    "shareOnly" to saved.shareOnly,
                    "expiresAt" to saved.expiresAtIso,
                ),
            )

            showCompletionNotification(
                notificationId = id.hashCode(),
                title = result.title,
                contentUri = saved.contentUri,
                mimeType = saved.mimeType,
                shareOnly = saved.shareOnly,
            )
        } catch (t: Throwable) {
            Log.e(TAG, "Erro no download $id ($url)", t)
            val message = extractReadableError(t)
            DownloadHistoryStore.updateDownloadState(
                context = applicationContext,
                id = id,
                url = url,
                platform = platform,
                format = normalizedFormat,
                status = "failed",
                progress = 0.0,
                errorMessage = message,
                shareOnly = shareOnly,
            )
            DownloadEventBus.emit(
                mapOf(
                    "id" to id,
                    "url" to url,
                    "platform" to platform,
                    "format" to normalizedFormat,
                    "status" to "failed",
                    "progress" to 0.0,
                    "etaSeconds" to 0L,
                    "errorMessage" to message,
                    "shareOnly" to shareOnly,
                ),
            )
            showFailureNotification(
                notificationId = id.hashCode(),
                platform = platform,
                errorMessage = message,
            )
        } finally {
            if (activeDownloads.decrementAndGet() <= 0) {
                stopForegroundCompat()
                stopSelf()
            }
        }
    }

    private fun buildProgressNotification(
        title: String,
        text: String,
        progressPercent: Int,
        indeterminate: Boolean,
    ): Notification {
        val openAppIntent = packageManager.getLaunchIntentForPackage(packageName)
        val pendingIntent = if (openAppIntent != null) {
            PendingIntent.getActivity(
                this,
                0,
                openAppIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        } else {
            null
        }

        return NotificationCompat.Builder(this, CHANNEL_PROGRESS_ID)
            .setSmallIcon(android.R.drawable.stat_sys_download)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setProgress(100, progressPercent, indeterminate)
            .apply {
                if (pendingIntent != null) setContentIntent(pendingIntent)
            }
            .build()
    }

    private fun showCompletionNotification(
        notificationId: Int,
        title: String,
        contentUri: Uri?,
        mimeType: String,
        shareOnly: Boolean = false,
    ) {
        val actionIntent = if (shareOnly && contentUri != null) {
            TempMediaManager.buildShareChooserIntent(
                context = this,
                contentUri = contentUri,
                mimeType = mimeType,
                title = title,
            )
        } else if (contentUri != null) {
            Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(contentUri, mimeType)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        } else {
            packageManager.getLaunchIntentForPackage(packageName)
        }

        val pendingIntent = if (actionIntent != null) {
            PendingIntent.getActivity(
                this,
                notificationId,
                actionIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        } else {
            null
        }

        val notification = NotificationCompat.Builder(this, CHANNEL_COMPLETE_ID)
            .setSmallIcon(
                if (shareOnly) android.R.drawable.ic_menu_share else android.R.drawable.stat_sys_download_done,
            )
            .setContentTitle(if (shareOnly) "Pronto para compartilhar" else "Download concluído")
            .setContentText(if (shareOnly) "$title • Expira em 1h" else title)
            .setAutoCancel(true)
            .apply {
                if (pendingIntent != null) {
                    setContentIntent(pendingIntent)
                    if (shareOnly) {
                        addAction(
                            android.R.drawable.ic_menu_share,
                            "Compartilhar",
                            pendingIntent,
                        )
                    }
                }
            }
            .build()

        notificationManager.notify(notificationId, notification)
    }

    private fun showFailureNotification(
        notificationId: Int,
        platform: String,
        errorMessage: String,
    ) {
        val notification = NotificationCompat.Builder(this, CHANNEL_COMPLETE_ID)
            .setSmallIcon(android.R.drawable.stat_notify_error)
            .setContentTitle("Falha no download ($platform)")
            .setContentText(errorMessage)
            .setAutoCancel(true)
            .build()

        notificationManager.notify(notificationId, notification)
    }

    private fun createNotificationChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return

        val progressChannel = NotificationChannel(
            CHANNEL_PROGRESS_ID,
            "Downloads em andamento",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Progresso dos downloads do BaixaAi"
        }

        val completeChannel = NotificationChannel(
            CHANNEL_COMPLETE_ID,
            "Downloads concluídos",
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = "Avisos de downloads finalizados ou com erro"
        }

        notificationManager.createNotificationChannel(progressChannel)
        notificationManager.createNotificationChannel(completeChannel)
    }

    companion object {
        private const val TAG = "DownloadService"
        private const val CHANNEL_PROGRESS_ID = "baixa_ai_download_progress"
        private const val CHANNEL_COMPLETE_ID = "baixa_ai_download_complete"
        private const val FOREGROUND_NOTIFICATION_ID = 1001

        const val ACTION_START_DOWNLOAD = "com.socialdownloader.app.action.START_DOWNLOAD"
        const val ACTION_CANCEL_DOWNLOAD = "com.socialdownloader.app.action.CANCEL_DOWNLOAD"
        const val EXTRA_ID = "id"
        const val EXTRA_URL = "url"
        const val EXTRA_FORMAT = "format"
        const val EXTRA_PLATFORM = "platform"
        const val EXTRA_SHARE_ONLY = "share_only"
        const val EXTRA_MAX_HEIGHT = "max_height"

        fun startDownload(
            context: Context,
            id: String,
            url: String,
            format: String,
            platform: String,
            shareOnly: Boolean = false,
            maxHeight: Int? = null,
        ) {
            val intent = Intent(context, DownloadService::class.java).apply {
                action = ACTION_START_DOWNLOAD
                putExtra(EXTRA_ID, id)
                putExtra(EXTRA_URL, url)
                putExtra(EXTRA_FORMAT, format)
                putExtra(EXTRA_PLATFORM, platform)
                putExtra(EXTRA_SHARE_ONLY, shareOnly)
                if (maxHeight != null && maxHeight > 0) {
                    putExtra(EXTRA_MAX_HEIGHT, maxHeight)
                }
            }
            try {
                ContextCompat.startForegroundService(context, intent)
            } catch (e: Exception) {
                Log.e(TAG, "Falha ao iniciar ForegroundService, tentando startService", e)
                runCatching { context.startService(intent) }
            }
        }

        fun cancelDownload(context: Context, id: String) {
            val intent = Intent(context, DownloadService::class.java).apply {
                action = ACTION_CANCEL_DOWNLOAD
                putExtra(EXTRA_ID, id)
            }
            context.startService(intent)
        }

        private val errorPrefixRegex = Regex("^ERROR:\\s*", RegexOption.IGNORE_CASE)

        fun extractReadableError(t: Throwable): String {
            val raw = (t.localizedMessage ?: t.message ?: t.javaClass.simpleName).trim()
            if (raw.isEmpty()) return "Falha ao baixar mídia."

            val lines = raw.lines()
                .map { it.trim() }
                .filter { it.isNotEmpty() }

            val errorLines = lines.filter { it.startsWith("ERROR:", ignoreCase = true) }
            if (errorLines.isNotEmpty()) {
                return errorLines
                    .joinToString(" ") { it.replaceFirst(errorPrefixRegex, "") }
                    .take(400)
                    .ifBlank { "Falha ao baixar mídia." }
            }

            val nonWarningLines = lines.filterNot { line ->
                line.startsWith("WARNING:", ignoreCase = true) ||
                    line.contains("older than 90 days", ignoreCase = true) ||
                    line.contains("yt-dlp --update", ignoreCase = true) ||
                    line.contains("strongly recommended", ignoreCase = true)
            }
            val chosen = if (nonWarningLines.isNotEmpty()) nonWarningLines else lines
            return chosen.joinToString(" ")
                .take(400)
                .ifBlank { "Falha ao baixar mídia." }
        }
    }
}
