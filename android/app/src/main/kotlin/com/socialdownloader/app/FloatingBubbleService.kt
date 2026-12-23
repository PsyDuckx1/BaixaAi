package com.socialdownloader.app

import android.animation.ObjectAnimator
import android.animation.ValueAnimator
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.content.res.ColorStateList
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.text.InputType
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowManager
import android.view.animation.AccelerateDecelerateInterpolator
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.roundToInt

class FloatingBubbleService : Service() {

    private data class PendingShare(
        val id: String,
        val filePath: String,
        val title: String?,
    )

    private data class SafeWindowBounds(
        val screenWidth: Int,
        val screenHeight: Int,
        val insetLeft: Int,
        val insetTop: Int,
        val insetRight: Int,
        val insetBottom: Int,
    ) {
        val safeLeft: Int get() = insetLeft
        val safeTop: Int get() = insetTop
        val safeRight: Int get() = (screenWidth - insetRight).coerceAtLeast(safeLeft)
        val safeBottom: Int get() = (screenHeight - insetBottom).coerceAtLeast(safeTop)
        val safeWidth: Int get() = (safeRight - safeLeft).coerceAtLeast(0)
        val safeHeight: Int get() = (safeBottom - safeTop).coerceAtLeast(0)
    }

    private lateinit var windowManager: WindowManager
    private lateinit var bubbleParams: WindowManager.LayoutParams
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()

    private var bubbleContainer: LinearLayout? = null
    private var bubbleCircleView: BubbleCircleView? = null
    private var readyPillView: TextView? = null
    private var readyPillAnimator: ObjectAnimator? = null

    private var dismissZoneView: FrameLayout? = null
    private var dismissCircleView: FrameLayout? = null
    private var dismissIconView: ImageView? = null
    private var isOverDismissZone = false
    @Volatile
    private var isStopping = false

    private var cardView: View? = null
    private var isExpanded = false

    private var activeDownloadId: String? = null
    private var activeProgress: Float = 0f
    private var isDownloading: Boolean = false
    private var pendingShare: PendingShare? = null

    private val downloadEventListener: (Map<String, Any?>) -> Unit = { event ->
        handleDownloadEvent(event)
    }

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        createNotificationChannel()
        DownloadEventBus.addListener(downloadEventListener)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            isStopping = true
            AppSettingsStore.updateFloatingBubbleEnabled(applicationContext, false)
            stopReadyAnimations()
            mainHandler.removeCallbacksAndMessages(null)
            hideKeyboard(cardView)
            hideDismissZone()
            removeViewSafely(bubbleContainer)
            removeViewSafely(cardView)
            bubbleContainer = null
            bubbleCircleView = null
            readyPillView = null
            cardView = null
            isExpanded = false
            stopForegroundCompat()
            stopSelf()
            return START_NOT_STICKY
        }

        startForegroundCompat(buildNotification())

        if (!AppSettingsStore.read(this).floatingBubbleEnabled || !Settings.canDrawOverlays(this)) {
            isStopping = true
            stopForegroundCompat()
            stopSelf()
            return START_NOT_STICKY
        }

        isStopping = false
        if (bubbleContainer == null && cardView == null) {
            mainHandler.post { showBubble() }
        }
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        isStopping = true
        DownloadEventBus.removeListener(downloadEventListener)
        stopReadyAnimations()
        mainHandler.removeCallbacksAndMessages(null)
        ioExecutor.shutdownNow()
        hideDismissZone()
        removeViewSafely(bubbleContainer)
        removeViewSafely(cardView)
        bubbleContainer = null
        bubbleCircleView = null
        readyPillView = null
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

    private fun handleDownloadEvent(event: Map<String, Any?>) {
        val id = event["id"]?.toString() ?: return
        val status = event["status"]?.toString() ?: return
        val progress = (event["progress"] as? Number)?.toFloat() ?: 0f
        val shareOnly = event["shareOnly"] as? Boolean ?: false

        when (status) {
            "queued", "downloading" -> {
                if (activeDownloadId == null || activeDownloadId == id) {
                    activeDownloadId = id
                    isDownloading = true
                    activeProgress = progress.coerceIn(0f, 1f)
                    updateBubbleVisualState()
                }
            }

            "completed" -> {
                if (activeDownloadId == id || activeDownloadId == null) {
                    activeDownloadId = null
                    isDownloading = false
                    activeProgress = 0f
                }
                if (shareOnly) {
                    val filePath = event["filePath"]?.toString()
                    val title = event["title"]?.toString()
                    if (!filePath.isNullOrBlank()) {
                        pendingShare = PendingShare(
                            id = id,
                            filePath = filePath,
                            title = title,
                        )
                    }
                }
                updateBubbleVisualState()
            }

            "failed", "canceled" -> {
                if (activeDownloadId == id) {
                    activeDownloadId = null
                    isDownloading = false
                    activeProgress = 0f
                    updateBubbleVisualState()
                }
            }
        }
    }

    private fun showBubble() {
        if (isStopping || !AppSettingsStore.read(this).floatingBubbleEnabled) {
            return
        }
        if (!Settings.canDrawOverlays(this)) {
            isStopping = true
            stopForegroundCompat()
            stopSelf()
            return
        }
        hideKeyboard(cardView)
        removeViewSafely(cardView)
        cardView = null
        isExpanded = false

        if (bubbleContainer != null) {
            updateBubbleVisualState()
            return
        }

        val bubbleSize = dp(BUBBLE_SIZE_DP)
        val bounds = resolveSafeWindowBounds()
        if (!::bubbleParams.isInitialized) {
            val (savedX, savedY) = loadSavedPosition(bounds, bubbleSize)
            bubbleParams = WindowManager.LayoutParams(
                bubbleSize,
                WindowManager.LayoutParams.WRAP_CONTENT,
                overlayWindowType(),
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                    WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT,
            ).apply {
                gravity = Gravity.TOP or Gravity.START
                x = savedX
                y = savedY
            }
        } else {
            val minX = bounds.safeLeft
            val maxX = (bounds.safeRight - bubbleSize).coerceAtLeast(minX)
            val minY = bounds.safeTop + dp(8)
            val maxY = (bounds.safeBottom - bubbleSize - dp(8)).coerceAtLeast(minY)
            bubbleParams.x = bubbleParams.x.coerceIn(minX, maxX)
            bubbleParams.y = bubbleParams.y.coerceIn(minY, maxY)
        }

        val container = createBubbleView()
        bubbleContainer = container
        runCatching { windowManager.addView(container, bubbleParams) }
        updateBubbleVisualState()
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

        stopReadyAnimations()
        hideDismissZone()
        removeViewSafely(bubbleContainer)
        bubbleContainer = null
        bubbleCircleView = null
        readyPillView = null

        val (card, urlInput) = createMiniCardView()
        cardView = card

        val bounds = resolveSafeWindowBounds()
        val margin = dp(20)
        val cardParams = WindowManager.LayoutParams(
            (bounds.safeWidth - (margin * 2)).coerceAtLeast(dp(240)),
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.CENTER
            softInputMode = WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE or
                WindowManager.LayoutParams.SOFT_INPUT_STATE_VISIBLE
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                fitInsetsTypes = WindowInsets.Type.systemBars() or
                    WindowInsets.Type.displayCutout() or
                    WindowInsets.Type.ime()
            } else {
                y = (bounds.insetTop - bounds.insetBottom) / 2
            }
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

    private fun createBubbleView(): LinearLayout {
        val tokens = ThemeTokens.resolve(this)
        val touchSlop = ViewConfiguration.get(this).scaledTouchSlop
        val bubbleSize = dp(BUBBLE_SIZE_DP)

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            clipChildren = false
            clipToPadding = false
        }

        val circle = BubbleCircleView(this, tokens).apply {
            layoutParams = LinearLayout.LayoutParams(bubbleSize, bubbleSize)
            elevation = dp(6).toFloat()
            contentDescription = "BaixaAi Acesso Rápido"
        }

        val readyPill = TextView(this).apply {
            text = "Pronto"
            gravity = Gravity.CENTER
            maxLines = 1
            includeFontPadding = false
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 9.5f)
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(tokens.onAccentSecondary)
            setPadding(dp(4), dp(2), dp(4), dp(2))
            background = GradientDrawable().apply {
                setColor(tokens.accentSecondary)
                cornerRadius = dp(999).toFloat()
            }
            visibility = View.GONE
            layoutParams = LinearLayout.LayoutParams(
                bubbleSize,
                ViewGroup.LayoutParams.WRAP_CONTENT,
            ).apply {
                topMargin = dp(6)
                gravity = Gravity.CENTER_HORIZONTAL
            }
        }

        container.addView(circle)
        container.addView(readyPill)

        bubbleCircleView = circle
        readyPillView = readyPill

        var initialX = 0
        var initialY = 0
        var initialTouchX = 0f
        var initialTouchY = 0f
        var dragging = false

        val touchListener = View.OnTouchListener { _, event ->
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
                        showDismissZone()
                    }
                    if (dragging) {
                        val bounds = resolveSafeWindowBounds()
                        val minX = bounds.safeLeft
                        val maxX = (bounds.safeRight - bubbleSize).coerceAtLeast(minX)
                        val minY = bounds.safeTop + dp(8)
                        val maxY = (bounds.safeBottom - bubbleSize - dp(8)).coerceAtLeast(minY)
                        val freeX = (initialX + dx).coerceIn(minX, maxX)
                        val freeY = (initialY + dy).coerceIn(minY, maxY)

                        val (offsetX, offsetY) = resolveBubbleCenterOffset(circle, bubbleSize)
                        val freeCenterX = freeX + offsetX
                        val freeCenterY = freeY + offsetY

                        val magneticTarget = updateDismissZoneHoverState(
                            bubbleCenterX = freeCenterX,
                            bubbleCenterY = freeCenterY,
                            bounds = bounds,
                        )

                        if (magneticTarget != null) {
                            bubbleParams.x = (magneticTarget.first - offsetX).roundToInt().coerceIn(minX, maxX)
                            bubbleParams.y = (magneticTarget.second - offsetY).roundToInt().coerceIn(minY, maxY)
                        } else {
                            bubbleParams.x = freeX
                            bubbleParams.y = freeY
                        }
                        runCatching { windowManager.updateViewLayout(container, bubbleParams) }
                    }
                    true
                }

                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    val wasDragging = dragging
                    val isUp = event.actionMasked == MotionEvent.ACTION_UP
                    val shouldDismiss = isUp && wasDragging && isOverDismissZone
                    dragging = false
                    hideDismissZone()

                    if (shouldDismiss) {
                        dismissServiceFromDropZone()
                    } else if (!wasDragging) {
                        if (isUp) {
                            onBubbleTapped()
                        }
                    } else {
                        val bounds = resolveSafeWindowBounds()
                        val midX = bounds.safeLeft + (bounds.safeWidth - bubbleSize) / 2
                        val leftSnap = bounds.safeLeft + dp(8)
                        val rightSnap = (bounds.safeRight - bubbleSize - dp(8)).coerceAtLeast(leftSnap)
                        bubbleParams.x = if (bubbleParams.x < midX) leftSnap else rightSnap
                        runCatching { windowManager.updateViewLayout(container, bubbleParams) }
                        savePosition(bubbleParams.x, bubbleParams.y)
                    }
                    true
                }

                else -> false
            }
        }

        container.setOnTouchListener(touchListener)
        circle.setOnTouchListener(touchListener)
        readyPill.setOnTouchListener(touchListener)

        return container
    }

    private fun onBubbleTapped() {
        val pending = pendingShare
        if (pending != null) {
            pendingShare = null
            updateBubbleVisualState()
            val opened = runCatching {
                TempMediaManager.openShareSheetForTempFile(
                    context = applicationContext,
                    filePath = pending.filePath,
                )
            }.getOrDefault(false)
            if (!opened) {
                Toast.makeText(
                    applicationContext,
                    "Arquivo temporário expirado ou indisponível.",
                    Toast.LENGTH_SHORT,
                ).show()
            }
            return
        }
        scheduleExpandMiniCard()
    }

    private fun updateBubbleVisualState() {
        val circle = bubbleCircleView ?: return
        val pill = readyPillView ?: return
        val tokens = ThemeTokens.resolve(this)
        val hasPendingShare = pendingShare != null

        circle.updateState(
            tokens = tokens,
            downloading = isDownloading,
            progress = activeProgress,
            readyToShare = hasPendingShare,
        )

        pill.setTextColor(tokens.onAccentSecondary)
        pill.background = GradientDrawable().apply {
            setColor(tokens.accentSecondary)
            cornerRadius = dp(999).toFloat()
        }

        if (hasPendingShare) {
            pill.visibility = View.VISIBLE
            startReadyPillPulse(pill)
        } else {
            stopReadyAnimations()
            pill.visibility = View.GONE
            pill.alpha = 1f
        }

        bubbleContainer?.let { container ->
            if (container.isAttachedToWindow) {
                runCatching { windowManager.updateViewLayout(container, bubbleParams) }
            }
        }
    }

    private fun startReadyPillPulse(pill: TextView) {
        if (readyPillAnimator?.isRunning == true) return
        readyPillAnimator = ObjectAnimator.ofFloat(pill, View.ALPHA, 1f, 0.55f, 1f).apply {
            duration = 1200L
            repeatCount = ValueAnimator.INFINITE
            interpolator = AccelerateDecelerateInterpolator()
            start()
        }
    }

    private fun stopReadyAnimations() {
        readyPillAnimator?.cancel()
        readyPillAnimator = null
        bubbleCircleView?.stopPulse()
    }

    private fun showDismissZone() {
        if (isStopping || dismissZoneView != null) return
        val tokens = ThemeTokens.resolve(this)
        val targetSize = dp(DISMISS_SIZE_DP)

        val circle = FrameLayout(this).apply {
            layoutParams = FrameLayout.LayoutParams(targetSize, targetSize, Gravity.CENTER)
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(tokens.card)
                setStroke(dp(2), tokens.border)
            }
            elevation = dp(8).toFloat()
            scaleX = 0.85f
            scaleY = 0.85f
        }

        val icon = ImageView(this).apply {
            setImageResource(R.drawable.ic_overlay_close)
            imageTintList = ColorStateList.valueOf(tokens.textPrimary)
            layoutParams = FrameLayout.LayoutParams(dp(24), dp(24), Gravity.CENTER)
        }
        circle.addView(icon)

        val root = FrameLayout(this).apply {
            clipChildren = false
            clipToPadding = false
            setPadding(dp(12), dp(12), dp(12), dp(12))
            alpha = 0f
            translationY = dp(24).toFloat()
            addView(circle)
        }

        val bounds = resolveSafeWindowBounds()
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
            y = dp(DISMISS_BOTTOM_MARGIN_DP) + bounds.insetBottom
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                fitInsetsTypes = 0
            }
        }

        dismissZoneView = root
        dismissCircleView = circle
        dismissIconView = icon
        isOverDismissZone = false

        val added = runCatching { windowManager.addView(root, params) }.isSuccess
        if (!added) {
            dismissZoneView = null
            dismissCircleView = null
            dismissIconView = null
            return
        }

        root.animate()
            .alpha(1f)
            .translationY(0f)
            .setDuration(150L)
            .setInterpolator(AccelerateDecelerateInterpolator())
            .start()
        circle.animate()
            .scaleX(1f)
            .scaleY(1f)
            .setDuration(150L)
            .setInterpolator(AccelerateDecelerateInterpolator())
            .start()
    }

    private fun resolveBubbleCenterOffset(circle: View, bubbleSize: Int): Pair<Float, Float> {
        if (circle.isAttachedToWindow && circle.width > 0 && circle.height > 0) {
            val loc = IntArray(2)
            circle.getLocationOnScreen(loc)
            val offsetX = loc[0] + circle.width / 2f - bubbleParams.x
            val offsetY = loc[1] + circle.height / 2f - bubbleParams.y
            return offsetX to offsetY
        }
        val half = bubbleSize / 2f
        return half to half
    }

    private fun resolveDismissTargetCenter(bounds: SafeWindowBounds): Pair<Float, Float> {
        val dismissCircle = dismissCircleView
        if (dismissCircle != null && dismissCircle.isAttachedToWindow && dismissCircle.width > 0 && dismissCircle.height > 0) {
            val loc = IntArray(2)
            dismissCircle.getLocationOnScreen(loc)
            val pendingTranslationY = dismissZoneView?.translationY ?: 0f
            val centerX = loc[0] + dismissCircle.width / 2f
            val centerY = loc[1] + dismissCircle.height / 2f - pendingTranslationY
            return centerX to centerY
        }
        val fallbackX = bounds.safeLeft + bounds.safeWidth / 2f
        val fallbackY =
            bounds.safeBottom - dp(DISMISS_BOTTOM_MARGIN_DP) - dp(DISMISS_SIZE_DP) / 2f - dp(12)
        return fallbackX to fallbackY
    }

    private fun updateDismissZoneHoverState(
        bubbleCenterX: Float,
        bubbleCenterY: Float,
        bounds: SafeWindowBounds,
    ): Pair<Float, Float>? {
        val (targetCenterX, targetCenterY) = resolveDismissTargetCenter(bounds)
        val distance = hypot((bubbleCenterX - targetCenterX).toDouble(), (bubbleCenterY - targetCenterY).toDouble())
        val hovered = distance <= dp(76).toDouble()

        if (hovered != isOverDismissZone) {
            isOverDismissZone = hovered
            if (hovered) {
                (bubbleCircleView ?: bubbleContainer)?.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
            }

            val tokens = ThemeTokens.resolve(this)
            val circle = dismissCircleView
            val icon = dismissIconView
            if (circle != null && icon != null) {
                circle.background = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    if (hovered) {
                        setColor(tokens.danger)
                        setStroke(dp(2), Color.WHITE)
                    } else {
                        setColor(tokens.card)
                        setStroke(dp(2), tokens.border)
                    }
                }
                icon.imageTintList = ColorStateList.valueOf(if (hovered) Color.WHITE else tokens.textPrimary)
                val scale = if (hovered) 1.14f else 1f
                circle.animate().scaleX(scale).scaleY(scale).setDuration(120L).start()
            }
        }

        return if (isOverDismissZone) targetCenterX to targetCenterY else null
    }

    private fun hideDismissZone() {
        dismissCircleView?.animate()?.cancel()
        dismissZoneView?.animate()?.cancel()
        removeViewSafely(dismissZoneView)
        dismissZoneView = null
        dismissCircleView = null
        dismissIconView = null
        isOverDismissZone = false
    }

    private fun dismissServiceFromDropZone() {
        isStopping = true
        stopReadyAnimations()
        mainHandler.removeCallbacksAndMessages(null)
        AppSettingsStore.updateFloatingBubbleEnabled(applicationContext, false)
        hideKeyboard(cardView)
        hideDismissZone()
        removeViewSafely(bubbleContainer)
        removeViewSafely(cardView)
        bubbleContainer = null
        bubbleCircleView = null
        readyPillView = null
        cardView = null
        isExpanded = false
        stopForegroundCompat()
        stopSelf()
    }

    private fun createMiniCardView(): Pair<View, EditText> {
        val settings = AppSettingsStore.read(this)
        val tokens = ThemeTokens.resolve(this, settings)
        var selectedShareOnly = settings.defaultShareOnly
        var selectedQuality = settings.defaultQuality
        var qualityExpanded = false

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
            setPadding(dp(18), dp(16), dp(18), dp(16))
            elevation = dp(12).toFloat()
            background = GradientDrawable().apply {
                setColor(tokens.card)
                cornerRadius = dp(20).toFloat()
                setStroke(dp(1), tokens.border)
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

        // Header
        val headerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val brandLogoView = ImageView(this).apply {
            setImageResource(tokens.logoDrawableRes)
            importantForAccessibility = android.view.View.IMPORTANT_FOR_ACCESSIBILITY_NO
            layoutParams = LinearLayout.LayoutParams(dp(26), dp(26)).apply {
                rightMargin = dp(4)
            }
        }

        val wordmarkView = ImageView(this).apply {
            setImageResource(tokens.wordmarkDrawableRes)
            scaleType = ImageView.ScaleType.FIT_CENTER
            contentDescription = "BaixaAi"
            layoutParams = LinearLayout.LayoutParams(dp(78), dp(19)).apply {
                rightMargin = dp(2)
            }
        }

        val subtitleView = TextView(this).apply {
            text = "• Acesso Rápido"
            setTextColor(tokens.textSecondary)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            maxLines = 1
            ellipsize = android.text.TextUtils.TruncateAt.END
            layoutParams = LinearLayout.LayoutParams(
                0,
                LinearLayout.LayoutParams.WRAP_CONTENT,
                1f,
            ).apply {
                rightMargin = dp(8)
            }
        }

        val closeButton = FrameLayout(this).apply {
            layoutParams = LinearLayout.LayoutParams(dp(32), dp(32))
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(tokens.elevated)
            }
            contentDescription = "Fechar"
            setOnClickListener { scheduleCollapseToBubble() }
            addView(
                ImageView(this@FloatingBubbleService).apply {
                    setImageResource(R.drawable.ic_overlay_close)
                    imageTintList = ColorStateList.valueOf(tokens.textSecondary)
                    layoutParams = FrameLayout.LayoutParams(dp(16), dp(16), Gravity.CENTER)
                },
            )
        }

        headerRow.addView(brandLogoView)
        headerRow.addView(wordmarkView)
        headerRow.addView(subtitleView)
        headerRow.addView(closeButton)
        card.addView(headerRow)

        // Input row
        val inputRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, dp(12), 0, dp(10))
        }

        val urlInput = EditText(this).apply {
            hint = "Cole o link do vídeo..."
            setHintTextColor(tokens.textSecondary)
            setTextColor(tokens.textPrimary)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            isSingleLine = true
            ellipsize = TextUtils.TruncateAt.END
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
            imeOptions = EditorInfo.IME_ACTION_DONE
            setPadding(dp(14), dp(11), dp(14), dp(11))
            background = GradientDrawable().apply {
                setColor(tokens.inputFill)
                cornerRadius = dp(14).toFloat()
                setStroke(dp(1), tokens.border)
            }
            layoutParams = LinearLayout.LayoutParams(
                0,
                LinearLayout.LayoutParams.WRAP_CONTENT,
                1f,
            ).apply {
                marginEnd = dp(8)
            }
        }

        val pasteButton = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(dp(12), dp(10), dp(12), dp(10))
            background = GradientDrawable().apply {
                setColor(tokens.elevated)
                cornerRadius = dp(14).toFloat()
                setStroke(dp(1), tokens.border)
            }
            addView(
                ImageView(this@FloatingBubbleService).apply {
                    setImageResource(R.drawable.ic_overlay_paste)
                    imageTintList = ColorStateList.valueOf(tokens.accent)
                    layoutParams = LinearLayout.LayoutParams(dp(15), dp(15)).apply {
                        marginEnd = dp(5)
                    }
                },
            )
            addView(
                TextView(this@FloatingBubbleService).apply {
                    text = "Colar"
                    setTextColor(tokens.textPrimary)
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
                    typeface = Typeface.DEFAULT_BOLD
                },
            )
        }

        inputRow.addView(urlInput)
        inputRow.addView(pasteButton)
        card.addView(inputRow)

        // Single-line controls: "Só enviar" chip + expandable quality pill
        val controlsRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, 0, dp(8))
        }

        val shareChipIcon = ImageView(this).apply {
            setImageResource(R.drawable.ic_overlay_share)
            layoutParams = LinearLayout.LayoutParams(dp(14), dp(14)).apply {
                marginEnd = dp(6)
            }
        }
        val shareChipLabel = TextView(this).apply {
            text = "Só enviar"
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
            typeface = Typeface.DEFAULT_BOLD
        }
        val shareChip = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), dp(7), dp(12), dp(7))
            addView(shareChipIcon)
            addView(shareChipLabel)
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.WRAP_CONTENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply {
                marginEnd = dp(8)
            }
        }

        fun applyShareChipStyle() {
            if (selectedShareOnly) {
                shareChip.background = GradientDrawable().apply {
                    setColor(tokens.accentSecondary)
                    cornerRadius = dp(999).toFloat()
                }
                shareChipIcon.imageTintList = ColorStateList.valueOf(tokens.onAccentSecondary)
                shareChipLabel.setTextColor(tokens.onAccentSecondary)
            } else {
                shareChip.background = GradientDrawable().apply {
                    setColor(tokens.card)
                    cornerRadius = dp(999).toFloat()
                    setStroke(dp(1), tokens.border)
                }
                shareChipIcon.imageTintList = ColorStateList.valueOf(tokens.textSecondary)
                shareChipLabel.setTextColor(tokens.textPrimary)
            }
        }
        applyShareChipStyle()

        shareChip.setOnClickListener {
            selectedShareOnly = !selectedShareOnly
            applyShareChipStyle()
        }

        val qualityLabelView = TextView(this).apply {
            text = ThemeTokens.qualityLabel(selectedQuality)
            setTextColor(tokens.textPrimary)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12.5f)
            typeface = Typeface.DEFAULT_BOLD
        }
        val qualityChevronView = ImageView(this).apply {
            setImageResource(R.drawable.ic_overlay_chevron_down)
            imageTintList = ColorStateList.valueOf(tokens.textSecondary)
            layoutParams = LinearLayout.LayoutParams(dp(16), dp(16)).apply {
                marginStart = dp(4)
            }
        }
        val qualityPill = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(12), dp(7), dp(10), dp(7))
            background = GradientDrawable().apply {
                setColor(tokens.elevated)
                cornerRadius = dp(999).toFloat()
                setStroke(dp(1), tokens.border)
            }
            addView(qualityLabelView)
            addView(qualityChevronView)
        }

        controlsRow.addView(shareChip)
        controlsRow.addView(qualityPill)
        card.addView(controlsRow)

        // Inline expandable quality selector (no PopupWindow)
        val qualityOptionsContainer = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            visibility = View.GONE
            setPadding(0, 0, 0, dp(10))
        }

        fun rebuildQualityOptions() {
            qualityOptionsContainer.removeAllViews()
            ThemeTokens.qualityOptions.forEachIndexed { index, (key, label) ->
                val isSelected = key == selectedQuality
                val optionView = TextView(this).apply {
                    text = label
                    gravity = Gravity.CENTER
                    maxLines = 1
                    setTextSize(TypedValue.COMPLEX_UNIT_SP, 11.5f)
                    typeface = Typeface.DEFAULT_BOLD
                    setTextColor(if (isSelected) tokens.onAccent else tokens.textPrimary)
                    setPadding(dp(6), dp(7), dp(6), dp(7))
                    background = GradientDrawable().apply {
                        setColor(if (isSelected) tokens.accent else tokens.inputFill)
                        cornerRadius = dp(12).toFloat()
                        if (!isSelected) {
                            setStroke(dp(1), tokens.border)
                        }
                    }
                    setOnClickListener {
                        selectedQuality = key
                        qualityLabelView.text = label
                        qualityExpanded = false
                        qualityOptionsContainer.visibility = View.GONE
                        qualityChevronView.rotation = 0f
                        rebuildQualityOptions()
                    }
                }
                val lp = LinearLayout.LayoutParams(
                    0,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    1f,
                ).apply {
                    if (index > 0) marginStart = dp(6)
                }
                qualityOptionsContainer.addView(optionView, lp)
            }
        }
        rebuildQualityOptions()

        qualityPill.setOnClickListener {
            qualityExpanded = !qualityExpanded
            qualityOptionsContainer.visibility = if (qualityExpanded) View.VISIBLE else View.GONE
            qualityChevronView.rotation = if (qualityExpanded) 180f else 0f
        }

        card.addView(qualityOptionsContainer)

        val errorView = TextView(this).apply {
            setTextColor(tokens.danger)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            visibility = View.GONE
            setPadding(0, 0, 0, dp(8))
        }
        card.addView(errorView)

        pasteButton.setOnClickListener {
            val clip = readClipboardText()
            val parsed = UrlSanitizer.parse(clip)
            if (parsed != null) {
                urlInput.setText(parsed.url)
                urlInput.setSelection(urlInput.text.length)
                errorView.visibility = View.GONE
            } else if (clip.isNotBlank()) {
                urlInput.setText(clip)
                urlInput.setSelection(urlInput.text.length)
                errorView.text = "Nenhum link suportado encontrado na área de transferência."
                errorView.visibility = View.VISIBLE
            } else {
                errorView.text = "Área de transferência vazia."
                errorView.visibility = View.VISIBLE
            }
        }

        // Actions row
        val actionsRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, dp(2), 0, 0)
        }

        val mp4Button = createActionButton(
            label = "Baixar MP4",
            backgroundColor = tokens.accent,
            textColor = tokens.onAccent,
            borderColor = null,
        ) {
            triggerDownload(
                urlInput = urlInput,
                errorView = errorView,
                format = "mp4",
                shareOnly = selectedShareOnly,
                qualityKey = selectedQuality,
            )
        }

        val audioButton = createActionButton(
            label = "Só Áudio",
            backgroundColor = tokens.elevated,
            textColor = tokens.textPrimary,
            borderColor = tokens.border,
        ) {
            triggerDownload(
                urlInput = urlInput,
                errorView = errorView,
                format = "audio",
                shareOnly = selectedShareOnly,
                qualityKey = selectedQuality,
            )
        }

        actionsRow.addView(
            mp4Button,
            LinearLayout.LayoutParams(0, dp(44), 1f).apply { marginEnd = dp(6) },
        )
        actionsRow.addView(
            audioButton,
            LinearLayout.LayoutParams(0, dp(44), 1f).apply { marginStart = dp(6) },
        )
        card.addView(actionsRow)

        return card to urlInput
    }

    private fun createActionButton(
        label: String,
        backgroundColor: Int,
        textColor: Int,
        borderColor: Int?,
        onClick: () -> Unit,
    ): TextView {
        return TextView(this).apply {
            text = label
            gravity = Gravity.CENTER
            setTextColor(textColor)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13.5f)
            typeface = Typeface.DEFAULT_BOLD
            background = GradientDrawable().apply {
                setColor(backgroundColor)
                cornerRadius = dp(999).toFloat()
                if (borderColor != null) {
                    setStroke(dp(1), borderColor)
                }
            }
            setOnClickListener { onClick() }
        }
    }

    private fun readClipboardText(): String {
        return runCatching {
            val manager = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            val clip = manager.primaryClip ?: return ""
            if (clip.itemCount <= 0) return ""
            clip.getItemAt(0)
                ?.coerceToText(this)
                ?.toString()
                ?.trim()
                .orEmpty()
        }.getOrDefault("")
    }

    private fun triggerDownload(
        urlInput: EditText,
        errorView: TextView,
        format: String,
        shareOnly: Boolean,
        qualityKey: String,
    ) {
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
        val maxHeight = ThemeTokens.qualityMaxHeight(qualityKey)
        val appContext = applicationContext

        activeDownloadId = downloadId
        isDownloading = true
        activeProgress = 0f

        ioExecutor.execute {
            DownloadHistoryStore.persistQueuedDownload(
                context = appContext,
                id = downloadId,
                url = parsed.url,
                platform = parsed.platform,
                format = format,
                shareOnly = shareOnly,
            )
            DownloadService.startDownload(
                context = appContext,
                id = downloadId,
                url = parsed.url,
                format = format,
                platform = parsed.platform,
                shareOnly = shareOnly,
                maxHeight = maxHeight,
            )
        }

        val formatLabel = if (format == "audio") "áudio" else "MP4"
        val modeSuffix = if (shareOnly) " para enviar" else ""
        Toast.makeText(
            applicationContext,
            "Baixando $formatLabel$modeSuffix (${parsed.platform})...",
            Toast.LENGTH_SHORT,
        ).show()

        scheduleCollapseToBubble()
    }

    private fun resolveSafeWindowBounds(): SafeWindowBounds {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val metrics = windowManager.currentWindowMetrics
            val bounds = metrics.bounds
            val insets = metrics.windowInsets.getInsets(
                WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout(),
            )
            return SafeWindowBounds(
                screenWidth = bounds.width(),
                screenHeight = bounds.height(),
                insetLeft = insets.left,
                insetTop = insets.top,
                insetRight = insets.right,
                insetBottom = insets.bottom,
            )
        }

        val dm = resources.displayMetrics
        val topInset = readSystemDimenPx("status_bar_height").coerceAtLeast(dp(24))
        val bottomInset = readSystemDimenPx("navigation_bar_height")
        return SafeWindowBounds(
            screenWidth = dm.widthPixels,
            screenHeight = dm.heightPixels,
            insetLeft = 0,
            insetTop = topInset,
            insetRight = 0,
            insetBottom = bottomInset,
        )
    }

    private fun readSystemDimenPx(name: String): Int {
        val resId = resources.getIdentifier(name, "dimen", "android")
        return if (resId > 0) resources.getDimensionPixelSize(resId) else 0
    }

    private fun loadSavedPosition(bounds: SafeWindowBounds, bubbleSize: Int): Pair<Int, Int> {
        val prefs = getSharedPreferences(BUBBLE_PREFS_NAME, Context.MODE_PRIVATE)
        val minX = bounds.safeLeft
        val maxX = (bounds.safeRight - bubbleSize).coerceAtLeast(minX)
        val minY = bounds.safeTop + dp(8)
        val maxY = (bounds.safeBottom - bubbleSize - dp(8)).coerceAtLeast(minY)
        val defaultX = (bounds.safeRight - bubbleSize - dp(8)).coerceIn(minX, maxX)
        val defaultY = (bounds.safeTop + bounds.safeHeight * 0.35f).toInt().coerceIn(minY, maxY)
        val savedX = prefs.getInt(KEY_POS_X, defaultX)
        val savedY = prefs.getInt(KEY_POS_Y, defaultY)
        val clampedX = savedX.coerceIn(minX, maxX)
        val clampedY = savedY.coerceIn(minY, maxY)
        return clampedX to clampedY
    }

    private fun savePosition(x: Int, y: Int) {
        getSharedPreferences(BUBBLE_PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putInt(KEY_POS_X, x)
            .putInt(KEY_POS_Y, y)
            .apply()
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
            .setSmallIcon(R.drawable.ic_overlay_download)
            .setContentTitle("BaixaAi • Acesso Rápido ativo")
            .setContentText("Toque no ícone flutuante para colar e baixar")
            .setOngoing(true)
            .setContentIntent(openPendingIntent)
            .addAction(0, "Fechar", stopPendingIntent)
            .build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Acesso Rápido",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Mantém o Acesso Rápido do BaixaAi ativo sobre outros apps"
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
        if (view == null) return
        view.animate().cancel()
        view.visibility = View.GONE
        val removedImmediately = runCatching {
            windowManager.removeViewImmediate(view)
        }.isSuccess
        if (!removedImmediately) {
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

    /**
     * Círculo de 48dp com anel de progresso de 3dp e pulso em accentSecondary
     * quando um download "Só enviar" está pronto para compartilhamento.
     */
    private inner class BubbleCircleView(
        context: Context,
        private var tokens: NativeThemeTokens,
    ) : FrameLayout(context) {

        private val ringStrokePx = TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            3f,
            resources.displayMetrics,
        )
        private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
        }
        private val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = ringStrokePx
        }
        private val progressPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = ringStrokePx
            strokeCap = Paint.Cap.ROUND
        }
        private val ringRect = RectF()
        private val iconView: ImageView

        private var downloading = false
        private var progress = 0f
        private var readyToShare = false
        private var pulseAlpha = 255
        private var pulseAnimator: ValueAnimator? = null

        init {
            setWillNotDraw(false)
            iconView = ImageView(context).apply {
                setImageResource(tokens.logoMarkDrawableRes)
                imageTintList = null
                layoutParams = LayoutParams(dp(34), dp(34), Gravity.CENTER)
            }
            addView(iconView)
        }

        fun updateState(
            tokens: NativeThemeTokens,
            downloading: Boolean,
            progress: Float,
            readyToShare: Boolean,
        ) {
            this.tokens = tokens
            this.downloading = downloading
            this.progress = progress.coerceIn(0f, 1f)
            this.readyToShare = readyToShare

            if (readyToShare) {
                iconView.setImageResource(R.drawable.ic_overlay_share)
                iconView.imageTintList = ColorStateList.valueOf(tokens.onAccent)
                iconView.layoutParams = LayoutParams(dp(22), dp(22), Gravity.CENTER)
            } else {
                iconView.setImageResource(tokens.logoMarkDrawableRes)
                iconView.imageTintList = null
                iconView.layoutParams = LayoutParams(dp(34), dp(34), Gravity.CENTER)
            }

            if (readyToShare) {
                startPulse()
            } else {
                stopPulse()
            }
            invalidate()
        }

        private fun startPulse() {
            if (pulseAnimator?.isRunning == true) return
            pulseAnimator = ValueAnimator.ofInt(255, 95, 255).apply {
                duration = 1200L
                repeatCount = ValueAnimator.INFINITE
                interpolator = AccelerateDecelerateInterpolator()
                addUpdateListener { anim ->
                    pulseAlpha = anim.animatedValue as Int
                    invalidate()
                }
                start()
            }
        }

        fun stopPulse() {
            pulseAnimator?.cancel()
            pulseAnimator = null
            pulseAlpha = 255
        }

        override fun onDetachedFromWindow() {
            stopPulse()
            super.onDetachedFromWindow()
        }

        override fun onDraw(canvas: Canvas) {
            val w = width.toFloat()
            val h = height.toFloat()
            val cx = w / 2f
            val cy = h / 2f
            val radius = (minOf(w, h) / 2f) - (ringStrokePx / 2f)

            fillPaint.color = if (readyToShare) tokens.accent else tokens.logoBackground
            canvas.drawCircle(cx, cy, radius, fillPaint)

            ringRect.set(
                cx - radius,
                cy - radius,
                cx + radius,
                cy + radius,
            )

            trackPaint.color = if (readyToShare) {
                if (tokens.isDark) {
                    Color.argb(90, 244, 242, 250)
                } else {
                    Color.argb(80, 255, 255, 255)
                }
            } else {
                tokens.border
            }
            canvas.drawOval(ringRect, trackPaint)

            when {
                readyToShare -> {
                    progressPaint.color = tokens.accentSecondary
                    progressPaint.alpha = pulseAlpha
                    canvas.drawOval(ringRect, progressPaint)
                }

                downloading -> {
                    progressPaint.color = tokens.accentSecondary
                    progressPaint.alpha = 255
                    val sweep = if (progress > 0.01f) 360f * progress else 72f
                    canvas.drawArc(ringRect, -90f, sweep, false, progressPaint)
                }
            }
        }
    }

    companion object {
        private const val CHANNEL_ID = "baixa_ai_bubble_channel"
        private const val NOTIFICATION_ID = 2002
        private const val ACTION_STOP = "com.socialdownloader.app.action.STOP_BUBBLE"
        private const val BUBBLE_PREFS_NAME = "baixa_ai_bubble_prefs"
        private const val KEY_POS_X = "bubble_x"
        private const val KEY_POS_Y = "bubble_y"
        private const val BUBBLE_SIZE_DP = 48
        private const val DISMISS_SIZE_DP = 56
        private const val DISMISS_BOTTOM_MARGIN_DP = 44

        fun start(context: Context) {
            val intent = Intent(context, FloatingBubbleService::class.java)
            ContextCompat.startForegroundService(context, intent)
        }

        fun stop(context: Context) {
            val intent = Intent(context, FloatingBubbleService::class.java)
            context.stopService(intent)
        }
    }
}
