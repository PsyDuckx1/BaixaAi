package com.socialdownloader.app

import android.content.Context
import android.content.res.Configuration
import android.graphics.Color

/**
 * Espelha os tokens de tema do Flutter (`AppThemeTokens` em `lib/theme/app_theme.dart`)
 * para os overlays nativos do Android (Modo Claro e Midnight Purple).
 */
data class NativeThemeTokens(
    val isDark: Boolean,
    val background: Int,
    val card: Int,
    val elevated: Int,
    val border: Int,
    val accent: Int,
    val accentSecondary: Int,
    val onAccent: Int,
    val onAccentSecondary: Int,
    val textPrimary: Int,
    val textSecondary: Int,
    val danger: Int,
    val inputFill: Int,
    val scrim: Int,
    val logoBackground: Int,
    val logoDrawableRes: Int,
    val logoMarkDrawableRes: Int,
    val wordmarkDrawableRes: Int,
)

object ThemeTokens {
    val light = NativeThemeTokens(
        isDark = false,
        background = Color.parseColor("#F6F6FA"),
        card = Color.parseColor("#FFFFFF"),
        elevated = Color.parseColor("#EFEAFF"),
        border = Color.parseColor("#DCD9E8"),
        accent = Color.parseColor("#7C5CFF"),
        accentSecondary = Color.parseColor("#0D9488"),
        onAccent = Color.WHITE,
        onAccentSecondary = Color.WHITE,
        textPrimary = Color.parseColor("#181426"),
        textSecondary = Color.parseColor("#5F5A73"),
        danger = Color.parseColor("#DC2626"),
        inputFill = Color.parseColor("#F6F6FA"),
        scrim = Color.parseColor("#66181426"),
        logoBackground = Color.parseColor("#EFEAFF"),
        logoDrawableRes = R.drawable.ic_brand_logo_light,
        logoMarkDrawableRes = R.drawable.ic_brand_mark_light,
        wordmarkDrawableRes = R.drawable.ic_brand_wordmark_light,
    )

    val midnightPurple = NativeThemeTokens(
        isDark = true,
        background = Color.parseColor("#0D0A14"),
        card = Color.parseColor("#161122"),
        elevated = Color.parseColor("#1F1830"),
        border = Color.parseColor("#32284A"),
        accent = Color.parseColor("#8A6EFF"),
        accentSecondary = Color.parseColor("#2EE6D6"),
        onAccent = Color.WHITE,
        onAccentSecondary = Color.parseColor("#06211F"),
        textPrimary = Color.parseColor("#F4F2FA"),
        textSecondary = Color.parseColor("#A89EC2"),
        danger = Color.parseColor("#F87171"),
        inputFill = Color.parseColor("#1F1830"),
        scrim = Color.parseColor("#990D0A14"),
        logoBackground = Color.parseColor("#1A132B"),
        logoDrawableRes = R.drawable.ic_brand_logo_dark,
        logoMarkDrawableRes = R.drawable.ic_brand_mark_dark,
        wordmarkDrawableRes = R.drawable.ic_brand_wordmark_dark,
    )

    fun resolve(context: Context, settings: NativeAppSettings = AppSettingsStore.read(context)): NativeThemeTokens {
        val useDark = when (settings.themeMode) {
            "dark" -> true
            "system" -> {
                val nightMask = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
                nightMask == Configuration.UI_MODE_NIGHT_YES
            }
            else -> false
        }
        return if (useDark) midnightPurple else light
    }

    fun qualityLabel(qualityKey: String): String = when (qualityKey) {
        "1080" -> "Até 1080p"
        "720" -> "Até 720p"
        "480" -> "Até 480p"
        else -> "Melhor"
    }

    fun qualityMaxHeight(qualityKey: String): Int? = when (qualityKey) {
        "1080" -> 1080
        "720" -> 720
        "480" -> 480
        else -> null
    }

    val qualityOptions: List<Pair<String, String>> = listOf(
        "best" to "Melhor",
        "1080" to "Até 1080p",
        "720" to "Até 720p",
        "480" to "Até 480p",
    )
}
