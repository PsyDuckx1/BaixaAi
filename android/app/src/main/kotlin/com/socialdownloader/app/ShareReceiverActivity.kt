package com.socialdownloader.app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import org.json.JSONObject

class ShareReceiverActivity : Activity() {

    private data class ShareSettings(
        val autoDownloadOnShare: Boolean = true,
        val defaultFormat: String = "mp4",
    )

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

        val settings = readShareSettings()
        if (settings.autoDownloadOnShare) {
            startDownloadAndClose(
                url = parsed.url,
                platform = parsed.platform,
                format = settings.defaultFormat,
            )
            return
        }

        showQuickChoiceOverlay(parsed.url, parsed.platform)
    }

    private fun showQuickChoiceOverlay(url: String, platform: String) {
        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.TRANSPARENT)
            setOnClickListener { finish() }
        }

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(18), dp(20), dp(18))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#1C1B1F"))
                cornerRadius = dp(24).toFloat()
                setStroke(dp(1), Color.parseColor("#35333B"))
            }
            elevation = dp(12).toFloat()
            isClickable = true
        }

        val headerRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val badgeView = TextView(this).apply {
            text = "BaixaAi • $platform"
            setTextColor(Color.parseColor("#D0BCFF"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(dp(10), dp(4), dp(10), dp(4))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#332D41"))
                cornerRadius = dp(12).toFloat()
            }
        }
        headerRow.addView(badgeView)

        val titleView = TextView(this).apply {
            text = "Escolha o formato"
            setTextColor(Color.parseColor("#E6E1E5"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, dp(12), 0, dp(4))
        }

        val urlView = TextView(this).apply {
            text = url
            setTextColor(Color.parseColor("#CAC4D0"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            maxLines = 2
            ellipsize = TextUtils.TruncateAt.END
            setPadding(0, 0, 0, dp(16))
        }

        val actionsRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val mp4Button = createActionButton(
            label = "Baixar MP4",
            backgroundColor = Color.parseColor("#D0BCFF"),
            textColor = Color.parseColor("#381E72"),
        ) {
            startDownloadAndClose(url = url, platform = platform, format = "mp4")
        }

        val mp3Button = createActionButton(
            label = "Só Áudio",
            backgroundColor = Color.parseColor("#4A4458"),
            textColor = Color.parseColor("#E8DEF8"),
        ) {
            startDownloadAndClose(url = url, platform = platform, format = "audio")
        }

        val mp4Params = LinearLayout.LayoutParams(0, dp(46), 1f).apply {
            marginEnd = dp(8)
        }
        val mp3Params = LinearLayout.LayoutParams(0, dp(46), 1f).apply {
            marginStart = dp(8)
        }

        actionsRow.addView(mp4Button, mp4Params)
        actionsRow.addView(mp3Button, mp3Params)

        val cancelButton = TextView(this).apply {
            text = "Cancelar"
            gravity = Gravity.CENTER
            setTextColor(Color.parseColor("#938F99"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            setPadding(dp(8), dp(12), dp(8), dp(2))
            setOnClickListener { finish() }
        }

        card.addView(headerRow)
        card.addView(titleView)
        card.addView(urlView)
        card.addView(actionsRow)
        card.addView(cancelButton)

        val cardParams = FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL,
        ).apply {
            setMargins(dp(16), dp(16), dp(16), dp(28))
        }

        root.addView(card, cardParams)
        setContentView(root)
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
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            typeface = Typeface.DEFAULT_BOLD
            background = GradientDrawable().apply {
                setColor(backgroundColor)
                cornerRadius = dp(14).toFloat()
            }
            setOnClickListener { onClick() }
        }
    }

    private fun startDownloadAndClose(
        url: String,
        platform: String,
        format: String,
    ) {
        val downloadId = (System.currentTimeMillis() * 1000L).toString()
        DownloadHistoryStore.persistQueuedDownload(
            context = applicationContext,
            id = downloadId,
            url = url,
            platform = platform,
            format = format,
        )

        DownloadService.startDownload(
            context = applicationContext,
            id = downloadId,
            url = url,
            format = format,
            platform = platform,
        )

        val formatLabel = if (format == "audio" || format == "mp3") "áudio" else "MP4"
        Toast.makeText(
            applicationContext,
            "Baixando $formatLabel ($platform)...",
            Toast.LENGTH_SHORT,
        ).show()

        finish()
        @Suppress("DEPRECATION")
        overridePendingTransition(0, 0)
    }

    private fun readShareSettings(): ShareSettings {
        val prefs = getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(SETTINGS_KEY, null) ?: return ShareSettings()
        return runCatching {
            val json = JSONObject(raw)
            val autoDownload = json.optBoolean("autoDownloadOnShare", true)
            val rawFormat = json.optString("defaultFormat", "mp4")
            val format = if (rawFormat == "audio" || rawFormat == "mp3") "audio" else "mp4"
            ShareSettings(
                autoDownloadOnShare = autoDownload,
                defaultFormat = format,
            )
        }.getOrDefault(ShareSettings())
    }

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics,
        ).toInt()
    }

    companion object {
        private const val FLUTTER_PREFS_NAME = "FlutterSharedPreferences"
        private const val SETTINGS_KEY = "flutter.baixa_ai_settings_v1"
    }
}
