package com.socialdownloader.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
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

    fun formatIsoUtc(millis: Long): String {
        val isoFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
            timeZone = TimeZone.getTimeZone("UTC")
        }
        return isoFormat.format(Date(millis))
    }

    private fun nowIso(): String = formatIsoUtc(System.currentTimeMillis())

    fun parseIsoMillis(raw: String?): Long? {
        if (raw.isNullOrBlank()) return null
        val trimmed = raw.trim()
        val isUtc = trimmed.endsWith("Z", ignoreCase = true)
        val withoutZ = if (isUtc) trimmed.dropLast(1) else trimmed

        // Normaliza fração de segundos para 3 dígitos (Dart pode gerar 6 dígitos).
        val dotIndex = withoutZ.indexOf('.')
        val normalized = if (dotIndex >= 0) {
            val beforeDot = withoutZ.substring(0, dotIndex)
            val fracDigits = withoutZ.substring(dotIndex + 1).takeWhile { it.isDigit() }
            val millisPart = fracDigits.padEnd(3, '0').take(3)
            "$beforeDot.$millisPart"
        } else {
            "$withoutZ.000"
        }

        return runCatching {
            val sdf = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US).apply {
                timeZone = if (isUtc) TimeZone.getTimeZone("UTC") else TimeZone.getDefault()
            }
            sdf.parse(normalized)?.time
        }.getOrNull()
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
        shareOnly: Boolean = false,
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
                    put("shareOnly", shareOnly)
                    put("expiresAt", JSONObject.NULL)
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
        shareOnly: Boolean? = null,
        expiresAt: String? = null,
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
                        if (shareOnly != null) {
                            obj.put("shareOnly", shareOnly)
                        }
                        if (expiresAt != null) {
                            obj.put("expiresAt", expiresAt)
                        } else if (shareOnly == false) {
                            obj.put("expiresAt", JSONObject.NULL)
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
                        put("shareOnly", shareOnly ?: false)
                        put("expiresAt", expiresAt ?: JSONObject.NULL)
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

    fun findItemById(context: Context, id: String): JSONObject? {
        synchronized(lock) {
            return runCatching {
                val prefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(DOWNLOADS_KEY, null) ?: return null
                val existing = JSONArray(raw)
                for (i in 0 until existing.length()) {
                    val obj = existing.optJSONObject(i) ?: continue
                    if (obj.optString("id") == id) {
                        return obj
                    }
                }
                null
            }.getOrNull()
        }
    }

    fun promoteItemToPermanent(
        context: Context,
        id: String,
        newFilePath: String,
    ): Boolean {
        synchronized(lock) {
            return runCatching {
                val prefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(DOWNLOADS_KEY, null) ?: return false
                val existing = JSONArray(raw)
                var changed = false
                for (i in 0 until existing.length()) {
                    val obj = existing.optJSONObject(i) ?: continue
                    if (obj.optString("id") == id) {
                        obj.put("shareOnly", false)
                        obj.put("expiresAt", JSONObject.NULL)
                        obj.put("filePath", newFilePath)
                        changed = true
                        break
                    }
                }
                if (changed) {
                    prefs.edit().putString(DOWNLOADS_KEY, existing.toString()).commit()
                }
                changed
            }.getOrDefault(false)
        }
    }

    /**
     * Marca entradas `shareOnly` expiradas (ou cujo arquivo temporário já não existe)
     * limpando `filePath` e retornando os IDs expirados para remoção em disco.
     */
    fun cleanupExpiredTempItems(
        context: Context,
        nowMs: Long = System.currentTimeMillis(),
    ): List<String> {
        synchronized(lock) {
            val expiredIds = mutableListOf<String>()
            runCatching {
                val prefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(DOWNLOADS_KEY, null) ?: return emptyList()
                val existing = JSONArray(raw)
                var changed = false

                for (i in 0 until existing.length()) {
                    val obj = existing.optJSONObject(i) ?: continue
                    val isShareOnly = obj.optBoolean("shareOnly", false)
                    if (!isShareOnly) continue

                    val status = obj.optString("status", "")
                    if (status != "completed") continue

                    val id = obj.optString("id", "")
                    val expiresAtRaw = obj.optString("expiresAt", "").takeIf { it.isNotBlank() && it != "null" }
                    val expiresAtMs = parseIsoMillis(expiresAtRaw)
                    val filePath = obj.optString("filePath", "").takeIf { it.isNotBlank() && it != "null" }
                    val fileMissing = !filePath.isNullOrBlank() && !File(filePath).exists()
                    val isExpiredByTime = expiresAtMs != null && nowMs >= expiresAtMs

                    if (isExpiredByTime || fileMissing) {
                        if (id.isNotBlank()) expiredIds.add(id)
                        if (!filePath.isNullOrBlank()) {
                            obj.put("filePath", JSONObject.NULL)
                            changed = true
                        }
                        if (expiresAtMs == null || expiresAtMs > nowMs) {
                            obj.put("expiresAt", formatIsoUtc(nowMs))
                            changed = true
                        }
                    }
                }

                if (changed) {
                    prefs.edit().putString(DOWNLOADS_KEY, existing.toString()).commit()
                }
            }
            return expiredIds
        }
    }

    data class PendingDownloadRecord(
        val id: String,
        val url: String,
        val platform: String,
        val format: String,
        val status: String,
        val shareOnly: Boolean,
    )

    fun listPendingDownloads(context: Context): List<PendingDownloadRecord> {
        synchronized(lock) {
            return runCatching {
                val prefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(DOWNLOADS_KEY, null) ?: return emptyList()
                val existing = JSONArray(raw)
                val result = mutableListOf<PendingDownloadRecord>()
                for (i in 0 until existing.length()) {
                    val obj = existing.optJSONObject(i) ?: continue
                    val status = obj.optString("status", "")
                    if (status != "queued" && status != "downloading") continue
                    val id = obj.optString("id", "").trim()
                    val url = obj.optString("url", "").trim()
                    if (id.isEmpty() || url.isEmpty()) continue
                    result.add(
                        PendingDownloadRecord(
                            id = id,
                            url = url,
                            platform = obj.optString("platform", "Mídia").ifBlank { "Mídia" },
                            format = normalizeFormat(obj.optString("format", "mp4")),
                            status = status,
                            shareOnly = obj.optBoolean("shareOnly", false),
                        ),
                    )
                }
                result
            }.getOrDefault(emptyList())
        }
    }

    fun markAllTempItemsExpired(
        context: Context,
        nowMs: Long = System.currentTimeMillis(),
    ) {
        synchronized(lock) {
            runCatching {
                val prefs = context.getSharedPreferences(FLUTTER_PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(DOWNLOADS_KEY, null) ?: return
                val existing = JSONArray(raw)
                var changed = false
                val nowStr = formatIsoUtc(nowMs)

                for (i in 0 until existing.length()) {
                    val obj = existing.optJSONObject(i) ?: continue
                    if (!obj.optBoolean("shareOnly", false)) continue
                    if (obj.optString("status", "") != "completed") continue

                    if (!obj.isNull("filePath")) {
                        obj.put("filePath", JSONObject.NULL)
                        changed = true
                    }
                    val expiresAtRaw = obj.optString("expiresAt", "").takeIf { it.isNotBlank() && it != "null" }
                    val expiresAtMs = parseIsoMillis(expiresAtRaw)
                    if (expiresAtMs == null || expiresAtMs > nowMs) {
                        obj.put("expiresAt", nowStr)
                        changed = true
                    }
                }

                if (changed) {
                    prefs.edit().putString(DOWNLOADS_KEY, existing.toString()).commit()
                }
            }
        }
    }
}
