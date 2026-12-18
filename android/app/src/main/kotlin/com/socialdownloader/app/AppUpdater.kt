package com.socialdownloader.app

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.SocketTimeoutException
import java.net.URL
import java.net.UnknownHostException
import java.util.concurrent.atomic.AtomicBoolean

object AppUpdater {
    private const val UPDATES_DIR_NAME = "app_updates"
    private const val APK_FILE_NAME = "BaixaAi-update.apk"
    private const val APK_PART_FILE_NAME = "BaixaAi-update.apk.part"
    private const val APK_MIME_TYPE = "application/vnd.android.package-archive"
    private const val USER_AGENT = "BaixaAi-Updater"
    private const val CONNECT_TIMEOUT_MS = 15_000
    private const val READ_TIMEOUT_MS = 30_000
    private const val BUFFER_SIZE = 16 * 1024
    private const val PROGRESS_THROTTLE_MS = 100L
    private const val MAX_REDIRECTS = 10

    private val isDownloading = AtomicBoolean(false)
    private val isCancelled = AtomicBoolean(false)

    @Volatile
    private var activeConnection: HttpURLConnection? = null

    private class DownloadCancelledException : Exception()

    fun getInstalledVersion(context: Context): Map<String, Any> {
        val packageInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.packageManager.getPackageInfo(
                context.packageName,
                PackageManager.PackageInfoFlags.of(0),
            )
        } else {
            @Suppress("DEPRECATION")
            context.packageManager.getPackageInfo(context.packageName, 0)
        }

        val versionName = packageInfo.versionName?.takeIf { it.isNotBlank() } ?: "0.0.0"
        val versionCode = PackageInfoCompat.getLongVersionCode(packageInfo)

        return mapOf(
            "versionName" to versionName,
            "versionCode" to versionCode,
        )
    }

    fun canInstallPackages(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return true
        }
        return context.packageManager.canRequestPackageInstalls()
    }

    fun openInstallPermissionSettings(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return true
        }
        return runCatching {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}"),
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            true
        }.getOrDefault(false)
    }

    fun downloadApk(
        context: Context,
        url: String,
        onEvent: (Map<String, Any?>) -> Unit,
    ) {
        if (!isDownloading.compareAndSet(false, true)) {
            onEvent(
                buildEvent(
                    status = "failed",
                    progress = 0.0,
                    downloadedBytes = 0L,
                    totalBytes = -1L,
                    error = "Já existe um download de atualização em andamento.",
                ),
            )
            return
        }

        isCancelled.set(false)
        val updatesDir = File(context.cacheDir, UPDATES_DIR_NAME)
        val partFile = File(updatesDir, APK_PART_FILE_NAME)
        val finalFile = File(updatesDir, APK_FILE_NAME)

        var downloadedBytes = 0L
        var totalBytes = -1L

        try {
            if (!updatesDir.exists() && !updatesDir.mkdirs()) {
                throw IOException("Não foi possível preparar o diretório de atualização.")
            }
            if (partFile.exists()) {
                partFile.delete()
            }

            val connection = openConnectionWithRedirects(url)
            try {
                val responseCode = connection.responseCode
                if (responseCode !in 200..299) {
                    throw IOException("Não foi possível baixar a atualização (HTTP $responseCode).")
                }

                totalBytes = connection.contentLengthLong
                val initialProgress = if (totalBytes > 0L) 0.0 else -1.0
                onEvent(
                    buildEvent(
                        status = "downloading",
                        progress = initialProgress,
                        downloadedBytes = 0L,
                        totalBytes = totalBytes,
                    ),
                )

                var lastEmitTimeMs = SystemClock.elapsedRealtime()
                var lastEmitPercent = if (totalBytes > 0L) 0 else -1

                connection.inputStream.use { input ->
                    FileOutputStream(partFile).use { output ->
                        val buffer = ByteArray(BUFFER_SIZE)
                        while (true) {
                            if (isCancelled.get() || Thread.currentThread().isInterrupted) {
                                throw DownloadCancelledException()
                            }

                            val bytesRead = input.read(buffer)
                            if (bytesRead == -1) {
                                break
                            }

                            if (isCancelled.get() || Thread.currentThread().isInterrupted) {
                                throw DownloadCancelledException()
                            }

                            output.write(buffer, 0, bytesRead)
                            downloadedBytes += bytesRead

                            val now = SystemClock.elapsedRealtime()
                            val progress = if (totalBytes > 0L) {
                                (downloadedBytes.toDouble() / totalBytes.toDouble()).coerceIn(0.0, 1.0)
                            } else {
                                -1.0
                            }
                            val percent = if (progress >= 0.0) (progress * 100.0).toInt() else -1

                            val shouldEmit = (now - lastEmitTimeMs) >= PROGRESS_THROTTLE_MS ||
                                (percent >= 0 && percent > lastEmitPercent)

                            if (shouldEmit) {
                                lastEmitTimeMs = now
                                lastEmitPercent = percent
                                onEvent(
                                    buildEvent(
                                        status = "downloading",
                                        progress = progress,
                                        downloadedBytes = downloadedBytes,
                                        totalBytes = totalBytes,
                                    ),
                                )
                            }
                        }
                        output.flush()
                    }
                }
            } finally {
                activeConnection = null
                runCatching { connection.disconnect() }
            }

            if (isCancelled.get() || Thread.currentThread().isInterrupted) {
                throw DownloadCancelledException()
            }

            val fileSize = partFile.length()
            if (fileSize <= 0L || !hasValidApkHeader(partFile)) {
                throw IOException("O arquivo de atualização baixado está inválido ou corrompido.")
            }

            if (finalFile.exists()) {
                finalFile.delete()
            }
            if (!partFile.renameTo(finalFile)) {
                partFile.copyTo(finalFile, overwrite = true)
                partFile.delete()
            }

            val resolvedTotalBytes = if (totalBytes > 0L) totalBytes else finalFile.length()
            onEvent(
                buildEvent(
                    status = "completed",
                    progress = 1.0,
                    downloadedBytes = finalFile.length(),
                    totalBytes = resolvedTotalBytes,
                    filePath = finalFile.absolutePath,
                ),
            )
        } catch (_: DownloadCancelledException) {
            runCatching { partFile.delete() }
            onEvent(
                buildEvent(
                    status = "cancelled",
                    progress = 0.0,
                    downloadedBytes = downloadedBytes,
                    totalBytes = totalBytes,
                ),
            )
        } catch (e: Exception) {
            runCatching { partFile.delete() }
            if (isCancelled.get()) {
                onEvent(
                    buildEvent(
                        status = "cancelled",
                        progress = 0.0,
                        downloadedBytes = downloadedBytes,
                        totalBytes = totalBytes,
                    ),
                )
            } else {
                onEvent(
                    buildEvent(
                        status = "failed",
                        progress = 0.0,
                        downloadedBytes = downloadedBytes,
                        totalBytes = totalBytes,
                        error = toFriendlyErrorMessage(e),
                    ),
                )
            }
        } finally {
            activeConnection = null
            isDownloading.set(false)
            isCancelled.set(false)
        }
    }

    fun cancelDownload(): Boolean {
        if (!isDownloading.get()) {
            return false
        }
        isCancelled.set(true)
        runCatching { activeConnection?.disconnect() }
        return true
    }

    fun installApk(context: Context, filePath: String): Boolean {
        if (!canInstallPackages(context)) {
            return false
        }

        return runCatching {
            val updatesDir = File(context.cacheDir, UPDATES_DIR_NAME).canonicalFile
            val apkFile = File(filePath).canonicalFile

            if (!apkFile.exists() || !apkFile.isFile) {
                return@runCatching false
            }
            if (apkFile.parentFile != updatesDir) {
                return@runCatching false
            }

            val uri = FileProvider.getUriForFile(
                context,
                "${context.packageName}.fileprovider",
                apkFile,
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, APK_MIME_TYPE)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            true
        }.getOrDefault(false)
    }

    fun cleanupUpdateCache(context: Context) {
        if (isDownloading.get()) {
            return
        }
        runCatching {
            val updatesDir = File(context.cacheDir, UPDATES_DIR_NAME)
            if (!updatesDir.exists() || !updatesDir.isDirectory) {
                return@runCatching
            }
            updatesDir.listFiles()?.forEach { file ->
                if (file.isFile) {
                    runCatching { file.delete() }
                }
            }
        }
    }

    private fun openConnectionWithRedirects(initialUrl: String): HttpURLConnection {
        var currentUrl = URL(initialUrl)

        repeat(MAX_REDIRECTS + 1) {
            if (isCancelled.get() || Thread.currentThread().isInterrupted) {
                throw DownloadCancelledException()
            }

            val protocol = currentUrl.protocol.lowercase()
            if (protocol != "http" && protocol != "https") {
                throw IOException("Endereço de atualização inválido.")
            }

            val connection = (currentUrl.openConnection() as HttpURLConnection).apply {
                instanceFollowRedirects = true
                connectTimeout = CONNECT_TIMEOUT_MS
                readTimeout = READ_TIMEOUT_MS
                requestMethod = "GET"
                setRequestProperty("User-Agent", USER_AGENT)
                setRequestProperty("Accept", "$APK_MIME_TYPE, application/octet-stream, */*")
            }
            activeConnection = connection

            val responseCode = connection.responseCode
            if (
                responseCode == HttpURLConnection.HTTP_MOVED_PERM ||
                responseCode == HttpURLConnection.HTTP_MOVED_TEMP ||
                responseCode == HttpURLConnection.HTTP_SEE_OTHER ||
                responseCode == 307 ||
                responseCode == 308
            ) {
                val location = connection.getHeaderField("Location")
                activeConnection = null
                runCatching { connection.disconnect() }

                if (location.isNullOrBlank()) {
                    throw IOException("Redirecionamento inválido ao baixar a atualização.")
                }
                currentUrl = URL(currentUrl, location)
            } else {
                return connection
            }
        }

        throw IOException("Muitos redirecionamentos ao baixar a atualização.")
    }

    private fun hasValidApkHeader(file: File): Boolean {
        if (!file.exists() || file.length() < 2L) {
            return false
        }
        return runCatching {
            FileInputStream(file).use { input ->
                val header = ByteArray(2)
                val read = input.read(header)
                read == 2 && header[0] == 0x50.toByte() && header[1] == 0x4B.toByte()
            }
        }.getOrDefault(false)
    }

    private fun toFriendlyErrorMessage(error: Exception): String {
        return when (error) {
            is UnknownHostException ->
                "Sem conexão com a internet para baixar a atualização."
            is SocketTimeoutException ->
                "Tempo esgotado ao baixar a atualização. Tente novamente."
            is IOException -> {
                val msg = error.message?.trim()
                if (!msg.isNullOrEmpty() && (
                        msg.startsWith("Não foi possível") ||
                            msg.startsWith("O arquivo") ||
                            msg.startsWith("Endereço") ||
                            msg.startsWith("Redirecionamento") ||
                            msg.startsWith("Muitos redirecionamentos")
                    )
                ) {
                    msg
                } else {
                    "Não foi possível concluir o download da atualização. Verifique sua conexão."
                }
            }
            else -> "Erro inesperado ao baixar a atualização."
        }
    }

    private fun buildEvent(
        status: String,
        progress: Double,
        downloadedBytes: Long,
        totalBytes: Long,
        filePath: String? = null,
        error: String? = null,
    ): Map<String, Any?> {
        return mapOf(
            "status" to status,
            "progress" to progress,
            "downloadedBytes" to downloadedBytes,
            "totalBytes" to totalBytes,
            "filePath" to filePath,
            "error" to error,
        )
    }
}
