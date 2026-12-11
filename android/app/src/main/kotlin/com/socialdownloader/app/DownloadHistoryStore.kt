package com.socialdownloader.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * Persiste downloads enfileirados em background (ShareReceiverActivity / FloatingBubbleService)
 * no mesmo armazenamento SharedPreferences lido pelo Flutter.
 */
object DownloadHistoryStore {
    private const val FLUTTER_PREFS_NAME = "FlutterSharedPreferences"
    private const val DOWNLOADS_KEY = "flutter.baixa_ai_downloads_v1"

    fun persistQueuedDownload(
        context: Context,
        id: String,
        url: String,
        platform: String,
        format: String,
    ) {
        runCatching {
            val prefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(DOWNLOADS_KEY, null)
            val existing = if (raw.isNullOrBlank()) JSONArray() else JSONArray(raw)

            val isoFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
                timeZone = TimeZone.getTimeZone("UTC")
            }

            val item = JSONObject().apply {
                put("id", id)
                put("url", url)
                put("title", "$platform • $url")
                put("platform", platform)
                put("format", format)
                put("status", "queued")
                put("progress", 0.0)
                put("filePath", JSONObject.NULL)
                put("createdAt", isoFormat.format(Date()))
                put("errorMessage", JSONObject.NULL)
            }

            val updated = JSONArray().apply {
                put(item)
                for (i in 0 until existing.length()) {
                    put(existing.get(i))
                }
            }
            prefs.edit().putString(DOWNLOADS_KEY, updated.toString()).apply()
        }
    }
}
