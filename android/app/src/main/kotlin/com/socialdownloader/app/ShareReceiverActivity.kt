package com.socialdownloader.app

import android.app.Activity
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat

class ShareReceiverActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIncomingIntent(intent)
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (intent != null) {
            handleIncomingIntent(intent)
        } else {
            finish()
        }
    }

    private fun handleIncomingIntent(intent: Intent) {
        val isSend = intent.action == Intent.ACTION_SEND
        val isText = intent.type == null || intent.type?.startsWith("text/") == true
        if (!isSend || !isText) {
            finish()
            return
        }

        val clipText = intent.clipData
            ?.takeIf { it.itemCount > 0 }
            ?.getItemAt(0)
            ?.coerceToText(this)
            ?.toString()

        val sharedText = intent.getStringExtra(Intent.EXTRA_TEXT)
            ?: intent.getStringExtra(Intent.EXTRA_SUBJECT)
            ?: clipText
            ?: ""

        val parsed = UrlSanitizer.parse(sharedText)
        if (parsed == null) {
            Toast.makeText(
                this,
                "Nenhum link válido encontrado para baixar.",
                Toast.LENGTH_SHORT,
            ).show()
            finish()
            return
        }

        val settings = AppSettingsStore.read(this)
        if (settings.autoDownloadOnShare) {
            startDownloadAndClose(
                url = parsed.url,
                platform = parsed.platform,
                format = settings.defaultFormat,
                shareOnly = settings.defaultShareOnly,
                qualityKey = settings.defaultQuality,
            )
            return
        }

        showQuickChoiceOverlay(parsed.url, parsed.platform, settings)
    }

    private fun showQuickChoiceOverlay(
        url: String,
        platform: String,
        settings: NativeAppSettings,
    ) {
        val tokens = ThemeTokens.resolve(this, settings)
        var selectedShareOnly = settings.defaultShareOnly
        var selectedQuality = settings.defaultQuality
        var qualityExpanded = false

        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.TRANSPARENT)
            setOnClickListener { finish() }
        }

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(18), dp(16), dp(18), dp(14))
            background = GradientDrawable().apply {
                setColor(tokens.card)
                cornerRadius = dp(20).toFloat()
                setStroke(dp(1), tokens.border)
            }
            elevation = dp(12).toFloat()
            isClickable = true
        }

        // Header
        val headerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val brandLogoView = ImageView(this).apply {
            setImageResource(tokens.logoDrawableRes)
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            layoutParams = LinearLayout.LayoutParams(dp(26), dp(26)).apply {
                rightMargin = dp(4)
            }
        }

        val wordmarkView = ImageView(this).apply {
            setImageResource(tokens.wordmarkDrawableRes)
            scaleType = ImageView.ScaleType.FIT_CENTER
            contentDescription = "BaixaAi"
            layoutParams = LinearLayout.LayoutParams(dp(78), dp(19)).apply {
                rightMargin = dp(6)
            }
        }

        val badgeView = TextView(this).apply {
            text = platform
            setTextColor(tokens.accent)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            typeface = Typeface.DEFAULT_BOLD
            maxLines = 1
            ellipsize = android.text.TextUtils.TruncateAt.END
            setPadding(dp(10), dp(4), dp(10), dp(4))
            background = GradientDrawable().apply {
                setColor(tokens.elevated)
                cornerRadius = dp(999).toFloat()
                setStroke(dp(1), tokens.border)
            }
        }

        val spacer = View(this).apply {
            layoutParams = LinearLayout.LayoutParams(0, 1, 1f)
        }

        val closeButton = FrameLayout(this).apply {
            layoutParams = LinearLayout.LayoutParams(dp(30), dp(30))
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(tokens.elevated)
            }
            contentDescription = "Fechar"
            setOnClickListener { finish() }
            addView(
                ImageView(this@ShareReceiverActivity).apply {
                    setImageResource(R.drawable.ic_overlay_close)
                    imageTintList = ColorStateList.valueOf(tokens.textSecondary)
                    layoutParams = FrameLayout.LayoutParams(dp(15), dp(15), Gravity.CENTER)
                },
            )
        }

        headerRow.addView(brandLogoView)
        headerRow.addView(wordmarkView)
        headerRow.addView(badgeView)
        headerRow.addView(spacer)
        headerRow.addView(closeButton)

        val urlView = TextView(this).apply {
            text = url
            setTextColor(tokens.textSecondary)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            setPadding(0, dp(10), 0, dp(12))
        }

        // Single-line controls: "Só enviar" chip + expandable quality pill
        val controlsRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, 0, dp(10))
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

        // Inline expandable quality options (no PopupWindow)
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

        // Single-line action buttons
        val actionsRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val mp4Button = createActionButton(
            label = "Baixar MP4",
            backgroundColor = tokens.accent,
            textColor = tokens.onAccent,
            borderColor = null,
        ) {
            startDownloadAndClose(
                url = url,
                platform = platform,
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
            startDownloadAndClose(
                url = url,
                platform = platform,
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

        card.addView(headerRow)
        card.addView(urlView)
        card.addView(controlsRow)
        card.addView(qualityOptionsContainer)
        card.addView(actionsRow)

        val baseLeft = dp(16)
        val baseTop = dp(16)
        val baseRight = dp(16)
        val baseBottom = dp(28)

        val cardParams = FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL,
        ).apply {
            setMargins(baseLeft, baseTop, baseRight, baseBottom)
        }

        root.addView(card, cardParams)
        ViewCompat.setOnApplyWindowInsetsListener(root) { _, windowInsets ->
            val insets = windowInsets.getInsets(
                WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout(),
            )
            val params = card.layoutParams as FrameLayout.LayoutParams
            params.setMargins(
                baseLeft + insets.left,
                baseTop + insets.top,
                baseRight + insets.right,
                baseBottom + insets.bottom,
            )
            card.layoutParams = params
            windowInsets
        }
        setContentView(root)
        ViewCompat.requestApplyInsets(root)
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

    private fun startDownloadAndClose(
        url: String,
        platform: String,
        format: String,
        shareOnly: Boolean,
        qualityKey: String,
    ) {
        val maxHeight = ThemeTokens.qualityMaxHeight(qualityKey)
        val downloadId = (System.currentTimeMillis() * 1000L).toString()
        DownloadHistoryStore.persistQueuedDownload(
            context = applicationContext,
            id = downloadId,
            url = url,
            platform = platform,
            format = format,
            shareOnly = shareOnly,
        )

        val started = DownloadService.startDownload(
            context = this,
            id = downloadId,
            url = url,
            format = format,
            platform = platform,
            shareOnly = shareOnly,
            maxHeight = maxHeight,
        )

        val formatLabel = if (format == "audio" || format == "mp3") "áudio" else "MP4"
        val modeSuffix = if (shareOnly) " para enviar" else ""
        val feedbackMessage = if (started) {
            "Baixando $formatLabel$modeSuffix ($platform)..."
        } else {
            "Não foi possível iniciar em segundo plano. Abra o BaixaAi para baixar."
        }
        Toast.makeText(
            applicationContext,
            feedbackMessage,
            Toast.LENGTH_SHORT,
        ).show()

        // Mantém a Activity transparente viva por um breve instante para o Android concluir
        // o despacho do startForegroundService antes de encerrar a tela de compartilhamento.
        Handler(Looper.getMainLooper()).postDelayed(
            {
                if (!isFinishing && !isDestroyed) {
                    finish()
                    @Suppress("DEPRECATION")
                    overridePendingTransition(0, 0)
                }
            },
            150L,
        )
    }

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics,
        ).toInt()
    }
}
