package com.swipeclean.app

import android.Manifest
import android.app.Activity
import android.app.PendingIntent
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.StatFs
import android.os.storage.StorageManager
import android.provider.MediaStore
import android.provider.Settings
import android.util.Size
import android.webkit.MimeTypeMap
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.swipeclean.app/storage"
        private const val REQUEST_MEDIA_TRASH = 4101
        private const val REQUEST_MEDIA_DELETE = 4102
        private const val REQUEST_MEDIA_RESTORE = 4103
    }

    private val ioExecutor = Executors.newFixedThreadPool(3)
    private var pendingIntentResult: MethodChannel.Result? = null
    private var pendingIntentCount: Int = 0

    private var methodChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = channel
        channel.setMethodCallHandler { call, result ->
            handleMethodCall(call, result)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val dataString = intent.dataString
        if (!dataString.isNullOrBlank() && dataString.startsWith("com.swipeclean.app://")) {
            methodChannel?.invokeMethod("onOAuthRedirect", dataString)
        }
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkPermissions" -> result.success(checkPermissionsState())
            "openAllFilesSettings" -> {
                openAllFilesAccessSettings()
                result.success(true)
            }
            "openAppSettings" -> {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
                result.success(true)
            }
            "launchOAuthUrl" -> {
                val url = call.argument<String>("url") ?: ""
                if (url.isBlank()) {
                    result.success(false)
                    return
                }
                try {
                    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                    startActivity(intent)
                    result.success(true)
                } catch (_: Exception) {
                    result.success(false)
                }
            }
            "getStorageOverview" -> {
                ioExecutor.execute {
                    val data = computeStorageOverview()
                    runOnUiThread { result.success(data) }
                }
            }
            "queryMediaStoreFiles" -> {
                val limit = call.argument<Int>("limit") ?: 100000
                val offset = call.argument<Int>("offset") ?: 0
                ioExecutor.execute {
                    try {
                        val items = queryMediaStore(limit = limit, offset = offset)
                        runOnUiThread { result.success(items) }
                    } catch (e: SecurityException) {
                        runOnUiThread { result.error("PERMISSION_DENIED", e.message, null) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("SCAN_ERROR", e.message, null) }
                    }
                }
            }
            "scanNonMediaFiles" -> {
                ioExecutor.execute {
                    try {
                        val items = scanNonMediaFileTree()
                        runOnUiThread { result.success(items) }
                    } catch (e: SecurityException) {
                        runOnUiThread { result.error("PERMISSION_DENIED", e.message, null) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("SCAN_ERROR", e.message, null) }
                    }
                }
            }
            "getThumbnailBytes" -> {
                val uriStr = call.argument<String>("uri")
                val width = call.argument<Int>("width") ?: 360
                val height = call.argument<Int>("height") ?: 360
                val mediaType = call.argument<Int>("mediaType") ?: MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE
                val mediaId = call.argument<Number>("mediaId")?.toLong() ?: -1L
                if (uriStr.isNullOrBlank()) {
                    result.success(null)
                    return
                }
                ioExecutor.execute {
                    val bytes = loadThumbnailBytes(uriStr, mediaId, mediaType, width, height)
                    runOnUiThread { result.success(bytes) }
                }
            }
            "trashMediaBatch" -> {
                val uris = call.argument<List<String>>("uris") ?: emptyList()
                launchMediaStoreBatchRequest(uris, REQUEST_MEDIA_TRASH, result)
            }
            "deleteMediaBatch" -> {
                val uris = call.argument<List<String>>("uris") ?: emptyList()
                launchMediaStoreBatchRequest(uris, REQUEST_MEDIA_DELETE, result)
            }
            "restoreMediaBatch" -> {
                val uris = call.argument<List<String>>("uris") ?: emptyList()
                launchMediaStoreBatchRequest(uris, REQUEST_MEDIA_RESTORE, result)
            }
            "moveToRecycleBin" -> {
                val path = call.argument<String>("path") ?: ""
                ioExecutor.execute {
                    try {
                        val binPath = moveFileToRecycleBin(path)
                        runOnUiThread { result.success(mapOf("binPath" to binPath)) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("MOVE_ERROR", e.message, null) }
                    }
                }
            }
            "restoreFromRecycleBin" -> {
                val binPath = call.argument<String>("binPath") ?: ""
                val originalPath = call.argument<String>("originalPath") ?: ""
                ioExecutor.execute {
                    try {
                        val restoredPath = restoreFileFromRecycleBin(binPath, originalPath)
                        runOnUiThread { result.success(mapOf("restoredPath" to restoredPath)) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("RESTORE_ERROR", e.message, null) }
                    }
                }
            }
            "deleteFilePermanently" -> {
                val path = call.argument<String>("path") ?: ""
                ioExecutor.execute {
                    try {
                        val deleted = File(path).let { !it.exists() || it.delete() }
                        runOnUiThread { result.success(deleted) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("DELETE_ERROR", e.message, null) }
                    }
                }
            }
            "fileExists" -> {
                val path = call.argument<String>("path") ?: ""
                result.success(path.isNotEmpty() && File(path).exists())
            }
            "readContentUriRange" -> {
                val uriStr = call.argument<String>("uri") ?: ""
                val offset = call.argument<Number>("offset")?.toLong() ?: 0L
                val length = call.argument<Int>("length") ?: 65536
                ioExecutor.execute {
                    try {
                        val bytes = readUriRange(uriStr, offset, length)
                        runOnUiThread { result.success(bytes) }
                    } catch (e: Exception) {
                        runOnUiThread { result.success(null) }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun checkPermissionsState(): Map<String, Any> {
        val sdk = Build.VERSION.SDK_INT
        val allFilesGranted = if (sdk >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
        }

        val imagesGranted = if (sdk >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_MEDIA_IMAGES) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_EXTERNAL_STORAGE) ==
                PackageManager.PERMISSION_GRANTED
        }

        val videoGranted = if (sdk >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_MEDIA_VIDEO) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            imagesGranted
        }

        val audioGranted = if (sdk >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_MEDIA_AUDIO) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            imagesGranted
        }

        val visualUserSelected = if (sdk >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            false
        }

        val isPartialMedia = sdk >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE &&
            visualUserSelected &&
            (!imagesGranted || !videoGranted)

        return mapOf(
            "allFilesGranted" to allFilesGranted,
            "mediaImagesGranted" to imagesGranted,
            "mediaVideoGranted" to videoGranted,
            "mediaAudioGranted" to audioGranted,
            "isPartialMediaAccess" to isPartialMedia,
            "sdkInt" to sdk
        )
    }

    private fun openAllFilesAccessSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val intent = Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION).apply {
                    data = Uri.parse("package:$packageName")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
            } catch (_: Exception) {
                val fallback = Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(fallback)
            }
        }
    }

    private fun computeStorageOverview(): Map<String, Long> {
        val stat = StatFs(Environment.getExternalStorageDirectory().path)
        val total = stat.totalBytes
        val free = stat.availableBytes
        val used = (total - free).coerceAtLeast(0L)
        return mapOf(
            "totalBytes" to total,
            "freeBytes" to free,
            "usedBytes" to used
        )
    }

    private fun getRecycleBinDir(): File {
        val base = getExternalFilesDir(null) ?: filesDir
        val bin = File(base, "recycle_bin")
        if (!bin.exists()) {
            bin.mkdirs()
        }
        return bin
    }

    private fun queryMediaStore(limit: Int, offset: Int): List<Map<String, Any?>> {
        val results = ArrayList<Map<String, Any?>>(minOf(limit, 2048))
        val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Files.getContentUri("external")
        }

        val projection = arrayListOf(
            MediaStore.Files.FileColumns._ID,
            MediaStore.Files.FileColumns.DISPLAY_NAME,
            MediaStore.Files.FileColumns.DATA,
            MediaStore.Files.FileColumns.SIZE,
            MediaStore.Files.FileColumns.DATE_MODIFIED,
            MediaStore.Files.FileColumns.DATE_ADDED,
            MediaStore.Files.FileColumns.MIME_TYPE,
            MediaStore.Files.FileColumns.MEDIA_TYPE,
            MediaStore.MediaColumns.WIDTH,
            MediaStore.MediaColumns.HEIGHT
        ).apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                add(MediaStore.MediaColumns.DURATION)
                add(MediaStore.MediaColumns.BUCKET_DISPLAY_NAME)
            }
        }.toTypedArray()

        val selection = "${MediaStore.Files.FileColumns.MEDIA_TYPE} IN (?,?,?) AND ${MediaStore.Files.FileColumns.SIZE} > 0"
        val selectionArgs = arrayOf(
            MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE.toString(),
            MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO.toString(),
            MediaStore.Files.FileColumns.MEDIA_TYPE_AUDIO.toString()
        )
        val sortOrder = "${MediaStore.Files.FileColumns.DATE_MODIFIED} DESC"
        val recyclePath = getRecycleBinDir().absolutePath

        contentResolver.query(collection, projection, selection, selectionArgs, sortOrder)?.use { cursor ->
            val idCol = cursor.getColumnIndexOrThrow(MediaStore.Files.FileColumns._ID)
            val nameCol = cursor.getColumnIndex(MediaStore.Files.FileColumns.DISPLAY_NAME)
            val dataCol = cursor.getColumnIndex(MediaStore.Files.FileColumns.DATA)
            val sizeCol = cursor.getColumnIndex(MediaStore.Files.FileColumns.SIZE)
            val modCol = cursor.getColumnIndex(MediaStore.Files.FileColumns.DATE_MODIFIED)
            val addedCol = cursor.getColumnIndex(MediaStore.Files.FileColumns.DATE_ADDED)
            val mimeCol = cursor.getColumnIndex(MediaStore.Files.FileColumns.MIME_TYPE)
            val typeCol = cursor.getColumnIndex(MediaStore.Files.FileColumns.MEDIA_TYPE)
            val widthCol = cursor.getColumnIndex(MediaStore.MediaColumns.WIDTH)
            val heightCol = cursor.getColumnIndex(MediaStore.MediaColumns.HEIGHT)
            val durationCol = cursor.getColumnIndex(MediaStore.MediaColumns.DURATION)
            val bucketCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                cursor.getColumnIndex(MediaStore.MediaColumns.BUCKET_DISPLAY_NAME)
            } else -1

            var skipped = 0
            while (cursor.moveToNext()) {
                if (skipped < offset) {
                    skipped++
                    continue
                }
                if (results.size >= limit) break

                val id = cursor.getLong(idCol)
                val path = if (dataCol >= 0) cursor.getString(dataCol) ?: "" else ""
                if (path.startsWith(recyclePath)) continue

                val size = if (sizeCol >= 0) cursor.getLong(sizeCol) else 0L
                if (size <= 0L) continue

                val mediaType = if (typeCol >= 0) cursor.getInt(typeCol) else MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE
                val contentUri = when (mediaType) {
                    MediaStore.Files.FileColumns.MEDIA_TYPE_IMAGE ->
                        ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id)
                    MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO ->
                        ContentUris.withAppendedId(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, id)
                    MediaStore.Files.FileColumns.MEDIA_TYPE_AUDIO ->
                        ContentUris.withAppendedId(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id)
                    else -> ContentUris.withAppendedId(collection, id)
                }

                val name = if (nameCol >= 0) cursor.getString(nameCol) else File(path).name
                val modSec = if (modCol >= 0) cursor.getLong(modCol) else 0L
                val addedSec = if (addedCol >= 0) cursor.getLong(addedCol) else 0L
                val effectiveSec = if (modSec > 0) modSec else addedSec
                val mime = if (mimeCol >= 0) cursor.getString(mimeCol) ?: "application/octet-stream" else "application/octet-stream"
                val width = if (widthCol >= 0) cursor.getInt(widthCol) else 0
                val height = if (heightCol >= 0) cursor.getInt(heightCol) else 0
                val duration = if (durationCol >= 0) cursor.getLong(durationCol) else 0L
                val bucket = if (bucketCol >= 0) cursor.getString(bucketCol) ?: "" else ""

                results.add(
                    mapOf(
                        "id" to id,
                        "contentUri" to contentUri.toString(),
                        "path" to path,
                        "name" to (name.ifBlank { "media_$id" }),
                        "size" to size,
                        "dateModifiedMs" to (effectiveSec * 1000L),
                        "mimeType" to mime,
                        "mediaType" to mediaType,
                        "width" to width,
                        "height" to height,
                        "durationMs" to duration,
                        "bucketName" to bucket
                    )
                )
            }
        }
        return results
    }

    private fun scanNonMediaFileTree(): List<Map<String, Any?>> {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && !Environment.isExternalStorageManager()) {
            return emptyList()
        }
        val roots = collectStorageRoots()
        val recyclePath = getRecycleBinDir().absolutePath
        val mediaExtensions = setOf(
            "jpg", "jpeg", "png", "webp", "heic", "heif", "gif", "bmp", "dng", "raw",
            "mp4", "mkv", "mov", "avi", "webm", "3gp", "m4v",
            "mp3", "m4a", "aac", "wav", "ogg", "opus", "flac", "amr"
        )

        val results = ArrayList<Map<String, Any?>>(512)
        val stack = ArrayDeque<File>()
        roots.forEach { if (it.exists() && it.canRead()) stack.addLast(it) }

        while (stack.isNotEmpty()) {
            val dir = stack.removeLast()
            val absPath = dir.absolutePath
            if (absPath.startsWith(recyclePath)) continue
            if (absPath.contains("/Android/data") || absPath.contains("/Android/obb")) continue
            if (dir.name.startsWith(".")) continue

            val children = dir.listFiles() ?: continue
            for (child in children) {
                if (child.name.startsWith(".")) continue
                if (child.isDirectory) {
                    if (!isSymlink(child)) {
                        stack.addLast(child)
                    }
                } else if (child.isFile) {
                    val size = child.length()
                    if (size <= 0L) continue
                    val ext = child.extension.lowercase()
                    if (mediaExtensions.contains(ext)) continue
                    val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
                        ?: "application/octet-stream"
                    results.add(
                        mapOf(
                            "path" to child.absolutePath,
                            "name" to child.name,
                            "size" to size,
                            "dateModifiedMs" to child.lastModified(),
                            "mimeType" to mime
                        )
                    )
                }
            }
        }
        return results
    }

    private fun collectStorageRoots(): List<File> {
        val roots = LinkedHashSet<File>()
        val primary = Environment.getExternalStorageDirectory()
        if (primary != null && primary.exists()) {
            roots.add(primary)
        }
        val storageManager = getSystemService(STORAGE_SERVICE) as? StorageManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && storageManager != null) {
            for (volume in storageManager.storageVolumes) {
                val dir = volume.directory
                if (dir != null && dir.exists() && dir.canRead()) {
                    roots.add(dir)
                }
            }
        }
        return roots.toList()
    }

    private fun isSymlink(file: File): Boolean {
        return try {
            val canon = file.canonicalFile
            canon != file.absoluteFile && file.parentFile?.canonicalFile?.let {
                File(it, file.name).canonicalPath != File(it, file.name).absolutePath
            } ?: false
        } catch (_: Exception) {
            false
        }
    }

    private fun loadThumbnailBytes(
        uriStr: String,
        mediaId: Long,
        mediaType: Int,
        width: Int,
        height: Int
    ): ByteArray? {
        return try {
            val uri = Uri.parse(uriStr)
            val bitmap: Bitmap? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                contentResolver.loadThumbnail(uri, Size(width, height), null)
            } else {
                @Suppress("DEPRECATION")
                when (mediaType) {
                    MediaStore.Files.FileColumns.MEDIA_TYPE_VIDEO ->
                        MediaStore.Video.Thumbnails.getThumbnail(
                            contentResolver, mediaId, MediaStore.Video.Thumbnails.MINI_KIND, null
                        )
                    else ->
                        MediaStore.Images.Thumbnails.getThumbnail(
                            contentResolver, mediaId, MediaStore.Images.Thumbnails.MINI_KIND, null
                        )
                }
            }
            if (bitmap == null) return null
            val out = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.JPEG, 82, out)
            bitmap.recycle()
            out.toByteArray()
        } catch (_: Exception) {
            null
        }
    }

    private fun launchMediaStoreBatchRequest(
        uriStrings: List<String>,
        requestCode: Int,
        result: MethodChannel.Result
    ) {
        if (uriStrings.isEmpty()) {
            result.success(mapOf("success" to true, "count" to 0))
            return
        }
        val uris = uriStrings.mapNotNull { runCatching { Uri.parse(it) }.getOrNull() }
        if (uris.isEmpty()) {
            result.success(mapOf("success" to true, "count" to 0))
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            if (pendingIntentResult != null) {
                result.error("BUSY", "Another MediaStore confirmation is already open.", null)
                return
            }
            try {
                val pendingIntent: PendingIntent = when (requestCode) {
                    REQUEST_MEDIA_TRASH -> MediaStore.createTrashRequest(contentResolver, uris, true)
                    REQUEST_MEDIA_RESTORE -> MediaStore.createTrashRequest(contentResolver, uris, false)
                    else -> MediaStore.createDeleteRequest(contentResolver, uris)
                }
                pendingIntentResult = result
                pendingIntentCount = uris.size
                startIntentSenderForResult(
                    pendingIntent.intentSender,
                    requestCode,
                    null,
                    0,
                    0,
                    0
                )
            } catch (e: Exception) {
                pendingIntentResult = null
                result.error("MEDIASTORE_REQUEST_FAILED", e.message, null)
            }
        } else {
            ioExecutor.execute {
                var count = 0
                for (uri in uris) {
                    try {
                        count += contentResolver.delete(uri, null, null)
                    } catch (_: Exception) {
                    }
                }
                runOnUiThread {
                    result.success(mapOf("success" to true, "count" to count))
                }
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_MEDIA_TRASH ||
            requestCode == REQUEST_MEDIA_DELETE ||
            requestCode == REQUEST_MEDIA_RESTORE
        ) {
            val callback = pendingIntentResult
            val count = pendingIntentCount
            pendingIntentResult = null
            pendingIntentCount = 0
            callback?.success(
                mapOf(
                    "success" to (resultCode == Activity.RESULT_OK),
                    "count" to if (resultCode == Activity.RESULT_OK) count else 0
                )
            )
        }
    }

    private fun moveFileToRecycleBin(sourcePath: String): String {
        val src = File(sourcePath)
        if (!src.exists()) {
            throw IllegalStateException("File no longer exists: $sourcePath")
        }
        val binDir = getRecycleBinDir()
        val safeName = src.name.replace(Regex("[^a-zA-Z0-9._-]"), "_")
        val dest = File(binDir, "${UUID.randomUUID()}_$safeName")

        if (src.renameTo(dest)) {
            MediaScannerConnection.scanFile(this, arrayOf(src.absolutePath), null, null)
            return dest.absolutePath
        }

        // Cross-volume fallback: copy + fsync + delete
        FileInputStream(src).use { input ->
            FileOutputStream(dest).use { output ->
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    val read = input.read(buffer)
                    if (read <= 0) break
                    output.write(buffer, 0, read)
                }
                output.flush()
                output.fd.sync()
            }
        }
        if (!src.delete()) {
            dest.delete()
            throw IllegalStateException("Could not remove original file after copy: $sourcePath")
        }
        MediaScannerConnection.scanFile(this, arrayOf(src.absolutePath), null, null)
        return dest.absolutePath
    }

    private fun restoreFileFromRecycleBin(binPath: String, originalPath: String): String {
        val src = File(binPath)
        if (!src.exists()) {
            throw IllegalStateException("Recycle bin file missing: $binPath")
        }
        var target = File(originalPath)
        target.parentFile?.let { parent ->
            if (!parent.exists()) parent.mkdirs()
        }
        if (target.exists()) {
            val base = target.nameWithoutExtension
            val ext = target.extension
            val suffix = "_restored_${System.currentTimeMillis()}"
            val newName = if (ext.isNotEmpty()) "$base$suffix.$ext" else "$base$suffix"
            target = File(target.parentFile, newName)
        }

        if (!src.renameTo(target)) {
            FileInputStream(src).use { input ->
                FileOutputStream(target).use { output ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val read = input.read(buffer)
                        if (read <= 0) break
                        output.write(buffer, 0, read)
                    }
                    output.flush()
                    output.fd.sync()
                }
            }
            src.delete()
        }
        MediaScannerConnection.scanFile(this, arrayOf(target.absolutePath), null, null)
        return target.absolutePath
    }

    private fun readUriRange(uriStr: String, offset: Long, length: Int): ByteArray? {
        val uri = Uri.parse(uriStr)
        contentResolver.openInputStream(uri)?.use { stream ->
            if (offset > 0) {
                var remaining = offset
                while (remaining > 0) {
                    val skipped = stream.skip(remaining)
                    if (skipped <= 0) break
                    remaining -= skipped
                }
            }
            val buffer = ByteArray(length)
            var totalRead = 0
            while (totalRead < length) {
                val read = stream.read(buffer, totalRead, length - totalRead)
                if (read <= 0) break
                totalRead += read
            }
            return buffer.copyOf(totalRead)
        }
        return null
    }
}
