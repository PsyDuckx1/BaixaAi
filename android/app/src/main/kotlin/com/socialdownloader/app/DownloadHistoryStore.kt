package com.socialdownloader.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * Persiste e atualiza downloads no mesmo armazenamento SharedPreferences lido pelo Flutter.
 */
object DownloadHistoryStore {
    private const val FLUTTER_PREFS_NAME = "FlutterSharedPreferences"
    private const val DOWNLOADS_KEY = "flutter.baixa_ai_downloads_v1"
    private val lock = Any()

    private fun nowIso(): String {
        val isoFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
            timeZone = TimeZone.getTimeZone("UTC")
        }
        return isoFormat.format(Date())
    }

    private fun normalizeFormat(format: String): String {
        return if (format.equals("audio", ignoreCase = true) ||
            format.equals("mp3", ignoreCase = true)
        ) {
            "audio"
        } else {
            "mp4"
        }
    }

    fun persistQueuedDownload(
        context: Context,
        id: String,
        url: String,
        platform: String,
        format: String,
    ) {
        synchronized(lock) {
            runCatching {
                val prefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(DOWNLOADS_KEY, null)
                val existing = if (raw.isNullOrBlank()) JSONArray() else JSONArray(raw)

                val item = JSONObject().apply {
                    put("id", id)
                    put("url", url)
                    put("title", "$platform • $url")
                    put("platform", platform)
                    put("format", normalizeFormat(format))
                    put("status", "queued")
                    put("progress", 0.0)
                    put("filePath", JSONObject.NULL)
                    put("createdAt", nowIso())
                    put("errorMessage", JSONObject.NULL)
                }

                val updated = JSONArray().apply {
                    put(item)
                    for (i in 0 until existing.length()) {
                        val obj = existing.optJSONObject(i)
                        if (obj != null && obj.optString("id") != id) {
                            put(obj)
                        }
                    }
                }
                prefs.edit().putString(DOWNLOADS_KEY, updated.toString()).commit()
            }
        }
    }

    fun updateDownloadState(
        context: Context,
        id: String,
        url: String,
        platform: String,
        format: String,
        status: String,
        progress: Double,
        title: String? = null,
        filePath: String? = null,
        errorMessage: String? = null,
    ) {
        synchronized(lock) {
            runCatching {
                val prefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(DOWNLOADS_KEY, null)
                val existing = if (raw.isNullOrBlank()) JSONArray() else JSONArray(raw)

                var found = false
                val updated = JSONArray()
                for (i in 0 until existing.length()) {
                    val obj = existing.optJSONObject(i) ?: continue
                    if (obj.optString("id") == id) {
                        found = true
                        obj.put("status", status)
                        obj.put("progress", progress.coerceIn(0.0, 1.0))
                        if (!title.isNullOrBlank()) {
                            obj.put("title", title)
                        }
                        if (!filePath.isNullOrBlank()) {
                            obj.put("filePath", filePath)
                        }
                        if (status == "failed") {
                            obj.put("errorMessage", errorMessage ?: "Falha ao baixar mídia.")
                        } else {
                            obj.put("errorMessage", JSONObject.NULL)
                        }
                    }
                    updated.put(obj)
                }

                if (!found) {
                    val created = JSONObject().apply {
                        put("id", id)
                        put("url", url)
                        put("title", if (!title.isNullOrBlank()) title else "$platform • $url")
                        put("platform", platform)
                        put("format", normalizeFormat(format))
                        put("status", status)
                        put("progress", progress.coerceIn(0.0, 1.0))
                        put("filePath", filePath ?: JSONObject.NULL)
                        put("createdAt", nowIso())
                        put(
                            "errorMessage",
                            if (status == "failed") (errorMessage ?: "Falha ao baixar mídia.") else JSONObject.NULL,
                        )
                    }
                    val withNew = JSONArray().apply {
                        put(created)
                        for (i in 0 until updated.length()) {
                            put(updated.get(i))
                        }
                    }
                    prefs.edit().putString(DOWNLOADS_KEY, withNew.toString()).commit()
                } else {
                    prefs.edit().putString(DOWNLOADS_KEY, updated.toString()).commit()
                }
            }
        }
    }
}
