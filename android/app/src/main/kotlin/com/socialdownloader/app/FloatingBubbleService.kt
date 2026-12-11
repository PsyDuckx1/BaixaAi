package com.socialdownloader.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.IBinder
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import kotlin.math.abs

class FloatingBubbleService : Service() {

    private lateinit var windowManager: WindowManager
    private lateinit var bubbleParams: WindowManager.LayoutParams
    private var bubbleView: View? = null
    private var cardView: View? = null
    private var isExpanded = false

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }

        if (!Settings.canDrawOverlays(this)) {
            stopSelf()
            return START_NOT_STICKY
        }

        startForeground(NOTIFICATION_ID, buildNotification())
        if (bubbleView == null && cardView == null) {
            showBubble()
        }
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        removeViewSafely(bubbleView)
        removeViewSafely(cardView)
        bubbleView = null
        cardView = null
        super.onDestroy()
    }

    private fun showBubble() {
        if (!Settings.canDrawOverlays(this)) {
            stopSelf()
            return
        }
        removeViewSafely(cardView)
        cardView = null
        isExpanded = false

        val size = dp(52)
        val metrics = resources.displayMetrics
        if (!::bubbleParams.isInitialized) {
            bubbleParams = WindowManager.LayoutParams(
                size,
                size,
                overlayWindowType(),
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT,
            ).apply {
                gravity = Gravity.TOP or Gravity.START
                x = metrics.widthPixels - size - dp(8)
                y = (metrics.heightPixels * 0.35f).toInt()
            }
        }

        val view = createBubbleView()
        bubbleView = view
        windowManager.addView(view, bubbleParams)
    }

    private fun expandMiniCard() {
        if (isExpanded || !Settings.canDrawOverlays(this)) return
        isExpanded = true

        removeViewSafely(bubbleView)
        bubbleView = null

        val card = createMiniCardView()
        cardView = card

        val cardParams = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.CENTER
            val margin = dp(20)
            horizontalMargin = 0f
            width = resources.displayMetrics.widthPixels - (margin * 2)
        }

        windowManager.addView(card, cardParams)
        card.requestFocus()
    }

    private fun collapseToBubble() {
        if (!isExpanded) return
        showBubble()
    }

    private fun createBubbleView(): View {
        val touchSlop = ViewConfiguration.get(this).scaledTouchSlop
        val size = dp(52)

        return TextView(this).apply {
            text = "↓"
            gravity = Gravity.CENTER
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 22f)
            typeface = Typeface.DEFAULT_BOLD
            alpha = 0.92f
            elevation = dp(8).toFloat()
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#6750A4"))
                setStroke(dp(2), Color.parseColor("#D0BCFF"))
            }
            contentDescription = "BaixaAi bolinha flutuante"

            var initialX = 0
            var initialY = 0
            var initialTouchX = 0f
            var initialTouchY = 0f
            var dragging = false

            setOnTouchListener { _, event ->
                when (event.actionMasked) {
                    MotionEvent.ACTION_DOWN -> {
                        initialX = bubbleParams.x
                        initialY = bubbleParams.y
                        initialTouchX = event.rawX
                        initialTouchY = event.rawY
                        dragging = false
                        true
                    }

                    MotionEvent.ACTION_MOVE -> {
                        val dx = (event.rawX - initialTouchX).toInt()
                        val dy = (event.rawY - initialTouchY).toInt()
                        if (!dragging && (abs(dx) > touchSlop || abs(dy) > touchSlop)) {
                            dragging = true
                        }
                        if (dragging) {
                            val metrics = resources.displayMetrics
                            bubbleParams.x = (initialX + dx).coerceIn(0, metrics.widthPixels - size)
                            bubbleParams.y = (initialY + dy).coerceIn(
                                dp(24),
                                metrics.heightPixels - size - dp(24),
                            )
                            runCatching { windowManager.updateViewLayout(this, bubbleParams) }
                        }
                        true
                    }

                    MotionEvent.ACTION_UP -> {
                        if (!dragging) {
                            expandMiniCard()
                        } else {
                            val metrics = resources.displayMetrics
                            val midX = (metrics.widthPixels - size) / 2
                            bubbleParams.x = if (bubbleParams.x < midX) {
                                dp(8)
                            } else {
                                metrics.widthPixels - size - dp(8)
                            }
                            runCatching { windowManager.updateViewLayout(this, bubbleParams) }
                        }
                        true
                    }

                    else -> false
                }
            }
        }
    }

    private fun createMiniCardView(): View {
        val card = object : LinearLayout(this) {
            override fun dispatchKeyEvent(event: KeyEvent): Boolean {
                if (event.keyCode == KeyEvent.KEYCODE_BACK && event.action == KeyEvent.ACTION_UP) {
                    collapseToBubble()
                    return true
                }
                return super.dispatchKeyEvent(event)
            }
        }.apply {
            orientation = LinearLayout.VERTICAL
            isFocusable = true
            isFocusableInTouchMode = true
            setPadding(dp(20), dp(18), dp(20), dp(18))
            elevation = dp(12).toFloat()
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#1C1B1F"))
                cornerRadius = dp(24).toFloat()
                setStroke(dp(1), Color.parseColor("#35333B"))
            }
            setOnTouchListener { _, event ->
                if (event.action == MotionEvent.ACTION_OUTSIDE) {
                    collapseToBubble()
                    true
                } else {
                    false
                }
            }
        }

        val headerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val titleView = TextView(this).apply {
            text = "BaixaAi"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            typeface = Typeface.DEFAULT_BOLD
            layoutParams = LinearLayout.LayoutParams(
                0,
                LinearLayout.LayoutParams.WRAP_CONTENT,
                1f,
            )
        }

        val closeButton = TextView(this).apply {
            text = "✕"
            gravity = Gravity.CENTER
            setTextColor(Color.parseColor("#CAC4D0"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
            setPadding(dp(8), dp(4), dp(8), dp(4))
            setOnClickListener { collapseToBubble() }
        }

        headerRow.addView(titleView)
        headerRow.addView(closeButton)
        card.addView(headerRow)

        val subtitleView = TextView(this).apply {
            text = "Colar e baixar da área de transferência"
            setTextColor(Color.parseColor("#CAC4D0"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            setPadding(0, dp(6), 0, dp(16))
        }
        card.addView(subtitleView)

        val actionsRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
        }

        val mp4Button = createActionButton(
            label = "Colar e Baixar MP4",
            backgroundColor = Color.parseColor("#6750A4"),
            textColor = Color.WHITE,
        ) {
            pasteAndDownload("mp4")
        }

        val audioButton = createActionButton(
            label = "Colar e Baixar Áudio",
            backgroundColor = Color.parseColor("#2B2930"),
            textColor = Color.parseColor("#E6E1E5"),
        ) {
            pasteAndDownload("mp3")
        }

        val mp4Params = LinearLayout.LayoutParams(0, dp(46), 1f).apply {
            marginEnd = dp(8)
        }
        val audioParams = LinearLayout.LayoutParams(0, dp(46), 1f).apply {
            marginStart = dp(8)
        }
        actionsRow.addView(mp4Button, mp4Params)
        actionsRow.addView(audioButton, audioParams)
        card.addView(actionsRow)

        return card
    }

    private fun createActionButton(
        label: String,
        backgroundColor: Int,
        textColor: Int,
        onClick: () -> Unit,
    ): TextView {
        return TextView(this).apply {
            text = label
            gravity = Gravity.CENTER
            setTextColor(textColor)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            typeface = Typeface.DEFAULT_BOLD
            background = GradientDrawable().apply {
                setColor(backgroundColor)
                cornerRadius = dp(14).toFloat()
            }
            setOnClickListener { onClick() }
        }
    }

    private fun pasteAndDownload(format: String) {
        val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clipText = clipboard.primaryClip
            ?.takeIf { it.itemCount > 0 }
            ?.getItemAt(0)
            ?.coerceToText(this)
            ?.toString()
            .orEmpty()

        val parsed = UrlSanitizer.parse(clipText)
        if (parsed == null) {
            Toast.makeText(
                applicationContext,
                "Nenhum link válido encontrado na área de transferência.",
                Toast.LENGTH_SHORT,
            ).show()
            collapseToBubble()
            return
        }

        val downloadId = (System.currentTimeMillis() * 1000L).toString()
        DownloadHistoryStore.persistQueuedDownload(
            context = applicationContext,
            id = downloadId,
            url = parsed.url,
            platform = parsed.platform,
            format = format,
        )

        DownloadService.startDownload(
            context = applicationContext,
            id = downloadId,
            url = parsed.url,
            format = format,
            platform = parsed.platform,
        )

        val formatLabel = if (format == "mp3") "áudio" else "MP4"
        Toast.makeText(
            applicationContext,
            "Baixando $formatLabel (${parsed.platform})...",
            Toast.LENGTH_SHORT,
        ).show()

        collapseToBubble()
    }

    private fun buildNotification(): Notification {
        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val openPendingIntent = PendingIntent.getActivity(
            this,
            0,
            openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val stopIntent = Intent(this, FloatingBubbleService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPendingIntent = PendingIntent.getService(
            this,
            1,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_sys_download_done)
            .setContentTitle("BaixaAi • Bolinha ativa")
            .setContentText("Toque na bolinha para colar e baixar")
            .setOngoing(true)
            .setContentIntent(openPendingIntent)
            .addAction(0, "Desativar", stopPendingIntent)
            .build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Bolinha flutuante",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Mantém a bolinha flutuante do BaixaAi ativa sobre outros apps"
            }
            manager.createNotificationChannel(channel)
        }
    }

    private fun overlayWindowType(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }
    }

    private fun removeViewSafely(view: View?) {
        if (view != null) {
            runCatching { windowManager.removeViewImmediate(view) }
        }
    }

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics,
        ).toInt()
    }

    companion object {
        private const val CHANNEL_ID = "baixa_ai_bubble_channel"
        private const val NOTIFICATION_ID = 2002
        private const val ACTION_STOP = "com.socialdownloader.app.action.STOP_BUBBLE"

        fun start(context: Context) {
            val intent = Intent(context, FloatingBubbleService::class.java)
            ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, FloatingBubbleService::class.java))
        }
    }
}
