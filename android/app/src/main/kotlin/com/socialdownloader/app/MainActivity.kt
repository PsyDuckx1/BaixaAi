package com.socialdownloader.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsControllerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val updateExecutor = Executors.newSingleThreadExecutor()
    private val apkUpdateExecutor = Executors.newSingleThreadExecutor()
    private val infoExecutor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val pendingNotificationPermissionResults = mutableListOf<MethodChannel.Result>()

    @Volatile
    private var updaterEventSink: EventChannel.EventSink? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        val initialTokens = ThemeTokens.resolve(this)
        window.setBackgroundDrawable(ColorDrawable(initialTokens.background))
        super.onCreate(savedInstanceState)
        window.setBackgroundDrawable(ColorDrawable(initialTokens.background))
        applySystemBarTheme(initialTokens)
        scheduleExpiredTempCleanup()
        scheduleUpdateCacheCleanup()
        scheduleEngineWarmup()
    }

    override fun onResume() {
        super.onResume()
        val currentTokens = ThemeTokens.resolve(this)
        window.setBackgroundDrawable(ColorDrawable(currentTokens.background))
        applySystemBarTheme(currentTokens)
        scheduleExpiredTempCleanup()
        runCatching { DownloadService.reconcilePendingDownloads(this) }
    }

    @Suppress("DEPRECATION")
    private fun applySystemBarTheme(tokens: NativeThemeTokens) {
        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = tokens.background
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
            window.isStatusBarContrastEnforced = false
        }
        val insetsController = WindowInsetsControllerCompat(window, window.decorView)
        insetsController.isAppearanceLightStatusBars = !tokens.isDark
        insetsController.isAppearanceLightNavigationBars = !tokens.isDark
    }

    private fun scheduleExpiredTempCleanup() {
        updateExecutor.execute {
            runCatching { TempMediaManager.cleanupExpired(applicationContext) }
        }
    }

    private fun scheduleUpdateCacheCleanup() {
        updateExecutor.execute {
            runCatching { AppUpdater.cleanupUpdateCache(applicationContext) }
        }
    }

    private fun scheduleEngineWarmup() {
        updateExecutor.execute {
            runCatching { YtdlpEngine.ensureInitialized(applicationContext) }
        }
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
        if (granted) {
            result.success(true)
            return
        }
        val shouldRequest = pendingNotificationPermissionResults.isEmpty()
        pendingNotificationPermissionResults.add(result)
        if (shouldRequest) {
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                REQUEST_NOTIFICATIONS_CODE,
            )
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_NOTIFICATIONS_CODE) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            val callbacks = pendingNotificationPermissionResults.toList()
            pendingNotificationPermissionResults.clear()
            callbacks.forEach { it.success(granted) }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            METHOD_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startDownload" -> {
                    val id = call.argument<String>("id")
                    val url = call.argument<String>("url")
                    val format = call.argument<String>("format") ?: "mp4"
                    val platform = call.argument<String>("platform") ?: "Mídia"
                    val shareOnly = call.argument<Boolean>("shareOnly") ?: false
                    val maxHeight = call.argument<Int>("maxHeight")

                    if (id.isNullOrBlank() || url.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "id e url são obrigatórios.", null)
                        return@setMethodCallHandler
                    }

                    DownloadService.startDownload(
                        context = this,
                        id = id,
                        url = url,
                        format = format,
                        platform = platform,
                        shareOnly = shareOnly,
                        maxHeight = maxHeight,
                    )
                    result.success(true)
                }

                "cancelDownload" -> {
                    val id = call.argument<String>("id")
                    if (id.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "id é obrigatório.", null)
                        return@setMethodCallHandler
                    }
                    DownloadService.cancelDownload(this, id)
                    result.success(true)
                }

                "updateYtdlp" -> {
                    updateExecutor.execute {
                        try {
                            val status = YtdlpEngine.update(applicationContext)
                            mainHandler.post { result.success(status) }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error(
                                    "UPDATE_FAILED",
                                    e.localizedMessage ?: "Erro ao atualizar yt-dlp.",
                                    null,
                                )
                            }
                        }
                    }
                }

                "ensureYtdlpUpdated" -> {
                    updateExecutor.execute {
                        val status = YtdlpEngine.ensureUpdatedIfNeeded(applicationContext)
                        mainHandler.post { result.success(status) }
                    }
                }

                "hasOverlayPermission" -> {
                    result.success(Settings.canDrawOverlays(this))
                }

                "requestNotificationPermission" -> {
                    requestNotificationPermission(result)
                }

                "startFloatingBubble" -> {
                    if (!Settings.canDrawOverlays(this)) {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName"),
                        )
                        startActivity(intent)
                        result.success(false)
                    } else {
                        FloatingBubbleService.start(this)
                        result.success(true)
                    }
                }

                "stopFloatingBubble" -> {
                    FloatingBubbleService.stop(this)
                    result.success(true)
                }

                "fetchVideoInfo" -> {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "url é obrigatória.", null)
                        return@setMethodCallHandler
                    }
                    val sanitized = UrlSanitizer.sanitize(url) ?: url.trim()
                    infoExecutor.execute {
                        try {
                            val info = YtdlpEngine.fetchVideoInfo(
                                context = applicationContext,
                                url = sanitized,
                            )
                            mainHandler.post { result.success(info.toMap()) }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error(
                                    "INFO_FAILED",
                                    e.localizedMessage ?: "Não foi possível obter informações do vídeo.",
                                    null,
                                )
                            }
                        }
                    }
                }

                "getTempCacheStats" -> {
                    updateExecutor.execute {
                        val stats = TempMediaManager.getTempCacheStats(applicationContext)
                        mainHandler.post { result.success(stats) }
                    }
                }

                "clearTempCache" -> {
                    updateExecutor.execute {
                        val removedCount = TempMediaManager.clearAllTempCache(applicationContext)
                        mainHandler.post { result.success(removedCount) }
                    }
                }

                "cleanupExpiredTempCache" -> {
                    val reconciled = runCatching {
                        DownloadService.reconcilePendingDownloads(this)
                    }.getOrDefault(0)
                    updateExecutor.execute {
                        val removedCount = TempMediaManager.cleanupExpired(applicationContext)
                        mainHandler.post { result.success(removedCount + reconciled) }
                    }
                }

                "promoteTempToGallery" -> {
                    val id = call.argument<String>("id")
                    if (id.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "id é obrigatório.", null)
                        return@setMethodCallHandler
                    }
                    updateExecutor.execute {
                        try {
                            val promoted = TempMediaManager.promoteTempToGallery(
                                context = applicationContext,
                                id = id,
                            )
                            mainHandler.post { result.success(promoted) }
                        } catch (e: Exception) {
                            mainHandler.post {
                                result.error(
                                    "PROMOTE_FAILED",
                                    e.localizedMessage ?: "Não foi possível salvar na galeria.",
                                    null,
                                )
                            }
                        }
                    }
                }

                "shareTempFile" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "filePath é obrigatório.", null)
                        return@setMethodCallHandler
                    }
                    val opened = runCatching {
                        TempMediaManager.openShareSheetForTempFile(
                            context = this,
                            filePath = filePath,
                        )
                    }.getOrDefault(false)
                    result.success(opened)
                }

                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EVENT_CHANNEL,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                DownloadEventBus.eventSink = events
            }

            override fun onCancel(arguments: Any?) {
                DownloadEventBus.eventSink = null
            }
        })

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            UPDATER_METHOD_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInstalledVersion" -> {
                    result.success(AppUpdater.getInstalledVersion(applicationContext))
                }

                "canInstallPackages" -> {
                    result.success(AppUpdater.canInstallPackages(applicationContext))
                }

                "openInstallPermissionSettings" -> {
                    result.success(AppUpdater.openInstallPermissionSettings(this))
                }

                "downloadUpdateApk" -> {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "url é obrigatória.", null)
                        return@setMethodCallHandler
                    }
                    apkUpdateExecutor.execute {
                        AppUpdater.downloadApk(
                            context = applicationContext,
                            url = url.trim(),
                        ) { event ->
                            mainHandler.post {
                                updaterEventSink?.success(event)
                            }
                        }
                    }
                    result.success(true)
                }

                "cancelUpdateDownload" -> {
                    result.success(AppUpdater.cancelDownload())
                }

                "installApk" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath.isNullOrBlank()) {
                        result.error("INVALID_ARGS", "filePath é obrigatório.", null)
                        return@setMethodCallHandler
                    }
                    result.success(AppUpdater.installApk(this, filePath))
                }

                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            UPDATER_EVENT_CHANNEL,
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                updaterEventSink = events
            }

            override fun onCancel(arguments: Any?) {
                updaterEventSink = null
            }
        })
    }

    override fun onDestroy() {
        pendingNotificationPermissionResults.clear()
        updaterEventSink = null
        AppUpdater.cancelDownload()
        updateExecutor.shutdownNow()
        apkUpdateExecutor.shutdownNow()
        infoExecutor.shutdownNow()
        super.onDestroy()
    }

    companion object {
        private const val METHOD_CHANNEL = "com.socialdownloader/ytdlp"
        private const val EVENT_CHANNEL = "com.socialdownloader/ytdlp_progress"
        private const val UPDATER_METHOD_CHANNEL = "com.socialdownloader/updater"
        private const val UPDATER_EVENT_CHANNEL = "com.socialdownloader/updater_progress"
        private const val REQUEST_NOTIFICATIONS_CODE = 3001
    }
}
