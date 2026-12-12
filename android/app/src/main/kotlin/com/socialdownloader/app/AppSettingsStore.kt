package com.socialdownloader.app

import android.content.Context
import org.json.JSONObject

data class NativeAppSettings(
    val floatingBubbleEnabled: Boolean = false,
    val defaultFormat: String = "mp4",
    val autoDownloadOnShare: Boolean = true,
    val themeMode: String = "light",
    val hasSeenTutorial: Boolean = false,
    val defaultQuality: String = "best",
    val defaultShareOnly: Boolean = false,
    val saveDirectoryMode: String = "downloads",
    val clipboardAutoDetect: Boolean = true,
) {
    val maxHeight: Int?
        get() = when (defaultQuality) {
            "1080" -> 1080
            "720" -> 720
            "480" -> 480
            else -> null
        }
}

/**
 * Lê e atualiza as configurações persistidas pelo Flutter em SharedPreferences
 * (`FlutterSharedPreferences` / chave `flutter.baixa_ai_settings_v1`).
 */
object AppSettingsStore {
    private const val FLUTTER_PREFS_NAME = "FlutterSharedPreferences"
    private const val SETTINGS_KEY = "flutter.baixa_ai_settings_v1"

    fun read(context: Context): NativeAppSettings {
        val prefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(SETTINGS_KEY, null) ?: return NativeAppSettings()
        return runCatching {
            val json = JSONObject(raw)
            val rawFormat = json.optString("defaultFormat", "mp4")
            val format = if (rawFormat == "audio" || rawFormat == "mp3") "audio" else "mp4"
            val rawTheme = json.optString("themeMode", "light")
            val themeMode = when (rawTheme) {
                "dark", "system", "light" -> rawTheme
                else -> "light"
            }
            val rawQuality = json.optString("defaultQuality", "best")
            val quality = when (rawQuality) {
                "1080", "720", "480", "best" -> rawQuality
                else -> "best"
            }
            val rawDir = json.optString("saveDirectoryMode", "downloads")
            val saveDir = if (rawDir == "movies") "movies" else "downloads"

            NativeAppSettings(
                floatingBubbleEnabled = json.optBoolean("floatingBubbleEnabled", false),
                defaultFormat = format,
                autoDownloadOnShare = json.optBoolean("autoDownloadOnShare", true),
                themeMode = themeMode,
                hasSeenTutorial = json.optBoolean("hasSeenTutorial", false),
                defaultQuality = quality,
                defaultShareOnly = json.optBoolean("defaultShareOnly", false),
                saveDirectoryMode = saveDir,
                clipboardAutoDetect = json.optBoolean("clipboardAutoDetect", true),
            )
        }.getOrDefault(NativeAppSettings())
    }

    fun updateFloatingBubbleEnabled(context: Context, enabled: Boolean) {
        runCatching {
            val prefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(SETTINGS_KEY, null)
            val json = if (raw.isNullOrBlank()) JSONObject() else JSONObject(raw)
            json.put("floatingBubbleEnabled", enabled)
            prefs.edit().putString(SETTINGS_KEY, json.toString()).commit()
        }
    }
}
