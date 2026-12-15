package com.socialdownloader.app

import android.content.ClipData
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import java.io.File

object TempMediaManager {
    const val SHARED_TEMP_DIR_NAME = "shared_temp"
    const val TEMP_TTL_MS = 60L * 60L * 1000L // 1 hora

    data class SavedMedia(
        val filePath: String,
        val contentUri: Uri?,
        val mimeType: String,
        val shareOnly: Boolean = false,
        val expiresAtIso: String? = null,
    )

    fun fileProviderAuthority(context: Context): String {
        return "${context.packageName}.fileprovider"
    }

    fun getSharedTempRoot(context: Context): File {
        return File(context.cacheDir, SHARED_TEMP_DIR_NAME)
    }

    fun getUriForTempFile(context: Context, file: File): Uri {
        return FileProvider.getUriForFile(context, fileProviderAuthority(context), file)
    }

    fun resolveMimeType(file: File): String {
        val ext = file.extension.lowercase()
        return MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
            ?: if (ext == "mp3" || ext == "m4a" || ext == "ogg" || ext == "wav") {
                "audio/mpeg"
            } else {
                "video/mp4"
            }
    }

    fun saveToTempCache(
        context: Context,
        id: String,
        sourceFile: File,
        nowMs: Long = System.currentTimeMillis(),
    ): SavedMedia {
        val itemDir = File(getSharedTempRoot(context), id).apply {
            if (exists()) deleteRecursively()
            mkdirs()
        }

        val targetFile = File(itemDir, sourceFile.name)
        val moved = sourceFile.renameTo(targetFile)
        if (!moved) {
            sourceFile.copyTo(targetFile, overwrite = true)
            sourceFile.delete()
        }
        targetFile.setLastModified(nowMs)

        val mimeType = resolveMimeType(targetFile)
        val contentUri = getUriForTempFile(context, targetFile)
        val expiresAtIso = DownloadHistoryStore.formatIsoUtc(nowMs + TEMP_TTL_MS)

        return SavedMedia(
            filePath = targetFile.absolutePath,
            contentUri = contentUri,
            mimeType = mimeType,
            shareOnly = true,
            expiresAtIso = expiresAtIso,
        )
    }

    fun saveToPublicStorage(
        context: Context,
        sourceFile: File,
        saveDirectoryMode: String = "downloads",
        nowMs: Long = System.currentTimeMillis(),
    ): SavedMedia {
        val mimeType = resolveMimeType(sourceFile)
        val isVideo = mimeType.startsWith("video/")
        val useMovies = saveDirectoryMode == "movies" && isVideo
        val nowSec = nowMs / 1000L

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val baseDir = if (useMovies) {
                Environment.DIRECTORY_MOVIES
            } else {
                Environment.DIRECTORY_DOWNLOADS
            }
            val relativePath = "$baseDir/BaixaAi"
            val collectionUri = if (useMovies) {
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            } else {
                MediaStore.Downloads.EXTERNAL_CONTENT_URI
            }

            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, sourceFile.name)
                put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
                put(MediaStore.MediaColumns.DATE_ADDED, nowSec)
                put(MediaStore.MediaColumns.DATE_MODIFIED, nowSec)
                put(MediaStore.MediaColumns.DATE_TAKEN, nowMs)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }

            val resolver = context.contentResolver
            val uri = resolver.insert(collectionUri, values)
                ?: throw IllegalStateException("Não foi possível criar arquivo no MediaStore.")

            try {
                resolver.openOutputStream(uri)?.use { out ->
                    sourceFile.inputStream().use { input ->
                        input.copyTo(out)
                    }
                } ?: throw IllegalStateException("Não foi possível gravar no MediaStore.")

                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                values.put(MediaStore.MediaColumns.DATE_ADDED, nowSec)
                values.put(MediaStore.MediaColumns.DATE_MODIFIED, nowSec)
                values.put(MediaStore.MediaColumns.DATE_TAKEN, nowMs)
                resolver.update(uri, values, null, null)

                // Reforça as datas após o scan inicial do MediaProvider ao sair de IS_PENDING.
                runCatching {
                    val timestampValues = ContentValues().apply {
                        put(MediaStore.MediaColumns.DATE_MODIFIED, nowSec)
                        put(MediaStore.MediaColumns.DATE_TAKEN, nowMs)
                    }
                    resolver.update(uri, timestampValues, null, null)
                }
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                throw e
            }

            @Suppress("DEPRECATION")
            val publicDir = File(
                Environment.getExternalStoragePublicDirectory(baseDir),
                "BaixaAi",
            )
            val publicFile = File(publicDir, sourceFile.name)
            runCatching {
                if (publicFile.exists()) {
                    publicFile.setLastModified(nowMs)
                }
            }
            val resolvedPath = if (publicFile.exists()) publicFile.absolutePath else uri.toString()

            return SavedMedia(
                filePath = resolvedPath,
                contentUri = uri,
                mimeType = mimeType,
                shareOnly = false,
                expiresAtIso = null,
            )
        } else {
            val baseDir = if (useMovies) {
                Environment.DIRECTORY_MOVIES
            } else {
                Environment.DIRECTORY_DOWNLOADS
            }
            @Suppress("DEPRECATION")
            val targetDir = File(
                Environment.getExternalStoragePublicDirectory(baseDir),
                "BaixaAi",
            ).apply { mkdirs() }

            val targetFile = File(targetDir, sourceFile.name)
            sourceFile.copyTo(targetFile, overwrite = true)
            targetFile.setLastModified(nowMs)

            var scannedUri: Uri? = null
            MediaScannerConnection.scanFile(
                context.applicationContext,
                arrayOf(targetFile.absolutePath),
                arrayOf(mimeType),
            ) { _, uri ->
                scannedUri = uri
            }

            return SavedMedia(
                filePath = targetFile.absolutePath,
                contentUri = scannedUri,
                mimeType = mimeType,
                shareOnly = false,
                expiresAtIso = null,
            )
        }
    }

    fun cleanupExpired(
        context: Context,
        nowMs: Long = System.currentTimeMillis(),
    ): Int {
        val tempRoot = getSharedTempRoot(context)
        var removedFiles = 0

        val expiredIds = DownloadHistoryStore.cleanupExpiredTempItems(context, nowMs)
        for (id in expiredIds) {
            val dir = File(tempRoot, id)
            if (dir.exists()) {
                dir.walkBottomUp().forEach { file ->
                    val wasFile = file.isFile
                    if (file.delete() && wasFile) {
                        removedFiles++
                    }
                }
            }
        }

        if (tempRoot.exists()) {
            tempRoot.walkBottomUp().forEach { file ->
                if (file == tempRoot) return@forEach
                if (file.isFile) {
                    val ageMs = nowMs - file.lastModified()
                    if (ageMs >= TEMP_TTL_MS) {
                        if (file.delete()) {
                            removedFiles++
                        }
                    }
                } else if (file.isDirectory) {
                    val children = file.listFiles()
                    if (children == null || children.isEmpty()) {
                        file.delete()
                    }
                }
            }
        }

        return removedFiles
    }

    fun getTempCacheStats(context: Context): Map<String, Any> {
        cleanupExpired(context)
        val tempDir = getSharedTempRoot(context)
        var fileCount = 0
        var totalBytes = 0L
        if (tempDir.exists()) {
            tempDir.walkTopDown().filter { it.isFile }.forEach { file ->
                fileCount++
                totalBytes += file.length()
            }
        }
        return mapOf(
            "fileCount" to fileCount,
            "totalBytes" to totalBytes,
        )
    }

    fun clearAllTempCache(context: Context): Int {
        val tempDir = getSharedTempRoot(context)
        var removedCount = 0
        if (tempDir.exists()) {
            tempDir.walkBottomUp().forEach { file ->
                if (file != tempDir) {
                    val wasFile = file.isFile
                    if (file.delete() && wasFile) {
                        removedCount++
                    }
                }
            }
        }
        DownloadHistoryStore.markAllTempItemsExpired(context)
        return removedCount
    }

    fun promoteTempToGallery(context: Context, id: String): Map<String, Any?> {
        val nowMs = System.currentTimeMillis()
        cleanupExpired(context, nowMs)

        val tempDir = File(getSharedTempRoot(context), id)
        val storedItem = DownloadHistoryStore.findItemById(context, id)
        val storedPath = storedItem?.optString("filePath", "")?.takeIf { it.isNotBlank() }

        val tempFile: File? = when {
            !storedPath.isNullOrBlank() && File(storedPath).isFile -> File(storedPath)
            tempDir.exists() -> tempDir.listFiles()?.firstOrNull { it.isFile }
            else -> null
        }

        if (tempFile == null || !tempFile.exists()) {
            throw IllegalStateException("Arquivo temporário expirado ou não encontrado.")
        }

        val settings = AppSettingsStore.read(context)
        val saved = saveToPublicStorage(
            context = context,
            sourceFile = tempFile,
            saveDirectoryMode = settings.saveDirectoryMode,
        )

        tempDir.deleteRecursively()
        if (tempFile.exists()) {
            tempFile.delete()
        }

        DownloadHistoryStore.promoteItemToPermanent(
            context = context,
            id = id,
            newFilePath = saved.filePath,
        )

        return mapOf(
            "id" to id,
            "filePath" to saved.filePath,
            "contentUri" to saved.contentUri?.toString(),
            "shareOnly" to false,
            "expiresAt" to null,
        )
    }

    fun buildShareChooserIntent(
        context: Context,
        contentUri: Uri,
        mimeType: String,
    ): Intent {
        val sendIntent = Intent(Intent.ACTION_SEND).apply {
            type = mimeType
            putExtra(Intent.EXTRA_STREAM, contentUri)
            clipData = ClipData.newRawUri("BaixaAi", contentUri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        return Intent.createChooser(sendIntent, "Compartilhar mídia").apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
    }

    fun openShareSheetForTempFile(
        context: Context,
        filePath: String,
    ): Boolean {
        val file = File(filePath)
        if (!file.exists() || !file.isFile) return false
        val tempRootCanonical = runCatching { getSharedTempRoot(context).canonicalPath }.getOrNull()
        val fileCanonical = runCatching { file.canonicalPath }.getOrNull()
        if (tempRootCanonical == null || fileCanonical == null || !fileCanonical.startsWith(tempRootCanonical)) {
            return false
        }

        val contentUri = getUriForTempFile(context, file)
        val mimeType = resolveMimeType(file)
        val chooser = buildShareChooserIntent(context, contentUri, mimeType)
        context.startActivity(chooser)
        return true
    }
}
