package com.socialdownloader.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val updateExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestNotificationPermissionIfNeeded()
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) {
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    REQUEST_NOTIFICATIONS_CODE,
                )
            }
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
    }

    override fun onDestroy() {
        updateExecutor.shutdownNow()
        super.onDestroy()
    }

    companion object {
        private const val METHOD_CHANNEL = "com.socialdownloader/ytdlp"
        private const val EVENT_CHANNEL = "com.socialdownloader/ytdlp_progress"
        private const val REQUEST_NOTIFICATIONS_CODE = 3001
    }
}
