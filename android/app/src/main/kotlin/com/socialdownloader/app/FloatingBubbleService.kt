package com.socialdownloader.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.text.InputType
import android.util.TypedValue
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import java.util.concurrent.Executors
import kotlin.math.abs

class FloatingBubbleService : Service() {

    private lateinit var windowManager: WindowManager
    private lateinit var bubbleParams: WindowManager.LayoutParams
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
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
            stopForegroundCompat()
            stopSelf()
            return START_NOT_STICKY
        }

        startForegroundCompat(buildNotification())

        if (!Settings.canDrawOverlays(this)) {
            stopForegroundCompat()
            stopSelf()
            return START_NOT_STICKY
        }

        if (bubbleView == null && cardView == null) {
            mainHandler.post { showBubble() }
        }
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        mainHandler.removeCallbacksAndMessages(null)
        ioExecutor.shutdownNow()
        removeViewSafely(bubbleView)
        removeViewSafely(cardView)
        bubbleView = null
        cardView = null
        super.onDestroy()
    }

    private fun startForegroundCompat(notification: Notification) {
        val serviceType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
        } else {
            0
        }
        ServiceCompat.startForeground(this, NOTIFICATION_ID, notification, serviceType)
    }

    private fun stopForegroundCompat() {
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
    }

    private fun showBubble() {
        if (!Settings.canDrawOverlays(this)) {
            stopSelf()
            return
        }
        hideKeyboard(cardView)
        removeViewSafely(cardView)
        cardView = null
        isExpanded = false

        if (bubbleView != null) return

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
        runCatching { windowManager.addView(view, bubbleParams) }
    }

    private fun scheduleExpandMiniCard() {
        mainHandler.post { expandMiniCard() }
    }

    private fun scheduleCollapseToBubble() {
        mainHandler.post { collapseToBubble() }
    }

    private fun expandMiniCard() {
        if (isExpanded || !Settings.canDrawOverlays(this)) return
        isExpanded = true

        removeViewSafely(bubbleView)
        bubbleView = null

        val (card, urlInput) = createMiniCardView()
        cardView = card

        val margin = dp(20)
        val cardParams = WindowManager.LayoutParams(
            resources.displayMetrics.widthPixels - (margin * 2),
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.CENTER
            softInputMode = WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE or
                WindowManager.LayoutParams.SOFT_INPUT_STATE_VISIBLE
        }

        val added = runCatching { windowManager.addView(card, cardParams) }.isSuccess
        if (!added) {
            cardView = null
            isExpanded = false
            showBubble()
            return
        }

        urlInput.requestFocus()
        mainHandler.postDelayed(
            {
                if (!isExpanded || cardView !== card) return@postDelayed
                val clip = readClipboardText()
                val parsed = UrlSanitizer.parse(clip)
                if (parsed != null && urlInput.text.isNullOrBlank()) {
                    urlInput.setText(parsed.url)
                    urlInput.setSelection(urlInput.text.length)
                }
            },
            150L,
        )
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
                            scheduleExpandMiniCard()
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

    private fun createMiniCardView(): Pair<View, EditText> {
        val card = object : LinearLayout(this) {
            override fun dispatchKeyEvent(event: KeyEvent): Boolean {
                if (event.keyCode == KeyEvent.KEYCODE_BACK && event.action == KeyEvent.ACTION_UP) {
                    scheduleCollapseToBubble()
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
                    scheduleCollapseToBubble()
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
            setPadding(dp(10), dp(4), dp(10), dp(4))
            setOnClickListener { scheduleCollapseToBubble() }
        }

        headerRow.addView(titleView)
        headerRow.addView(closeButton)
        card.addView(headerRow)

        val subtitleView = TextView(this).apply {
            text = "Cole o link abaixo ou toque em Colar"
            setTextColor(Color.parseColor("#CAC4D0"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            setPadding(0, dp(6), 0, dp(10))
        }
        card.addView(subtitleView)

        val inputRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val urlInput = EditText(this).apply {
            hint = "https://..."
            setHintTextColor(Color.parseColor("#938F99"))
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            isSingleLine = true
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
            imeOptions = EditorInfo.IME_ACTION_DONE
            setPadding(dp(12), dp(10), dp(12), dp(10))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#2B2930"))
                cornerRadius = dp(12).toFloat()
                setStroke(dp(1), Color.parseColor("#49454F"))
            }
        }

        val errorView = TextView(this).apply {
            setTextColor(Color.parseColor("#F2B8B5"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            setPadding(0, dp(6), 0, 0)
            visibility = View.GONE
        }

        val pasteButton = createActionButton(
            label = "Colar",
            backgroundColor = Color.parseColor("#4A4458"),
            textColor = Color.parseColor("#E8DEF8"),
        ) {
            urlInput.requestFocus()
            val clip = readClipboardText()
            if (clip.isBlank()) {
                errorView.text = "Área de transferência vazia. Toque e segure no campo para colar."
                errorView.visibility = View.VISIBLE
            } else {
                val parsed = UrlSanitizer.parse(clip)
                urlInput.setText(parsed?.url ?: clip)
                urlInput.setSelection(urlInput.text.length)
                errorView.visibility = View.GONE
            }
        }

        val inputParams = LinearLayout.LayoutParams(0, dp(44), 1f).apply {
            marginEnd = dp(8)
        }
        val pasteParams = LinearLayout.LayoutParams(dp(72), dp(44))
        inputRow.addView(urlInput, inputParams)
        inputRow.addView(pasteButton, pasteParams)
        card.addView(inputRow)
        card.addView(errorView)

        val spacer = View(this).apply {
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dp(14),
            )
        }
        card.addView(spacer)

        val actionsRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
        }

        val mp4Button = createActionButton(
            label = "Baixar MP4",
            backgroundColor = Color.parseColor("#6750A4"),
            textColor = Color.WHITE,
        ) {
            triggerDownload(urlInput, errorView, "mp4")
        }

        val audioButton = createActionButton(
            label = "Só Áudio",
            backgroundColor = Color.parseColor("#2B2930"),
            textColor = Color.parseColor("#E6E1E5"),
        ) {
            triggerDownload(urlInput, errorView, "audio")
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

        return Pair(card, urlInput)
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

    private fun readClipboardText(): String {
        return runCatching {
            val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            clipboard.primaryClip
                ?.takeIf { it.itemCount > 0 }
                ?.getItemAt(0)
                ?.coerceToText(this)
                ?.toString()
                ?.trim()
                .orEmpty()
        }.getOrDefault("")
    }

    private fun triggerDownload(urlInput: EditText, errorView: TextView, format: String) {
        val rawText = urlInput.text?.toString()?.trim().orEmpty().ifBlank {
            readClipboardText()
        }

        val parsed = UrlSanitizer.parse(rawText)
        if (parsed == null) {
            errorView.text = "Cole um link válido antes de baixar."
            errorView.visibility = View.VISIBLE
            return
        }

        errorView.visibility = View.GONE
        val downloadId = (System.currentTimeMillis() * 1000L).toString()
        val appContext = applicationContext

        ioExecutor.execute {
            DownloadHistoryStore.persistQueuedDownload(
                context = appContext,
                id = downloadId,
                url = parsed.url,
                platform = parsed.platform,
                format = format,
            )
            DownloadService.startDownload(
                context = appContext,
                id = downloadId,
                url = parsed.url,
                format = format,
                platform = parsed.platform,
            )
        }

        val formatLabel = if (format == "audio") "áudio" else "MP4"
        Toast.makeText(
            applicationContext,
            "Baixando $formatLabel (${parsed.platform})...",
            Toast.LENGTH_SHORT,
        ).show()

        scheduleCollapseToBubble()
    }

    private fun hideKeyboard(view: View?) {
        val target = view ?: return
        runCatching {
            val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
            imm.hideSoftInputFromWindow(target.windowToken, 0)
        }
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
        if (view != null && view.isAttachedToWindow) {
            runCatching { windowManager.removeView(view) }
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
