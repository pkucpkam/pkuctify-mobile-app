package com.pkucpkam.pkuctify

import android.content.ContentUris
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.util.Size
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

/**
 * Kế thừa AudioServiceActivity (bắt buộc cho just_audio_background).
 *
 * Kênh "pkuctify/media" đọc thẳng MediaStore thay vì dùng plugin bên thứ ba:
 *  - getSongs   : danh sách bài hát (MediaStore đã index sẵn, không quét file)
 *  - scanFolder : quét đệ quy một thư mục do người dùng chọn, đọc metadata
 *  - getArtwork : ảnh bìa album đã thu nhỏ về đúng cỡ cần, nén JPEG
 *  - sdkInt     : phiên bản Android, để chọn đúng quyền cần xin
 * Mọi truy vấn chạy trên luồng nền, trả kết quả về luồng chính.
 */
class MainActivity : AudioServiceActivity() {

    companion object {
        private const val CHANNEL = "pkuctify/media"
        private const val MIN_DURATION_MS = "30000" // bỏ qua nhạc chuông, ghi âm ngắn

        // Dùng chung cho mọi Activity; 2 luồng là đủ, tránh tranh CPU.
        private val worker = Executors.newFixedThreadPool(2)
        private val mainHandler = Handler(Looper.getMainLooper())
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sdkInt" -> result.success(Build.VERSION.SDK_INT)

                    "getSongs" -> worker.execute {
                        try {
                            val songs = querySongs()
                            mainHandler.post { result.success(songs) }
                        } catch (e: Exception) {
                            mainHandler.post { result.error("QUERY_FAILED", e.message, null) }
                        }
                    }

                    "scanFolder" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("BAD_ARGS", "Thiếu đường dẫn thư mục", null)
                        } else {
                            worker.execute {
                                try {
                                    val songs = scanFolder(path)
                                    mainHandler.post { result.success(songs) }
                                } catch (e: Exception) {
                                    mainHandler.post { result.error("SCAN_FAILED", e.message, null) }
                                }
                            }
                        }
                    }

                    "getArtwork" -> {
                        val albumId = call.argument<Number>("albumId")?.toLong()
                        val size = call.argument<Number>("size")?.toInt() ?: 240
                        if (albumId == null) {
                            result.success(null)
                        } else {
                            worker.execute {
                                val bytes = try {
                                    loadArtwork(albumId, size)
                                } catch (e: Exception) {
                                    null
                                }
                                mainHandler.post { result.success(bytes) }
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private val audioExtensions = setOf("mp3", "m4a", "flac", "ogg", "opus", "wav", "aac")

    /** Quét đệ quy một thư mục, đọc metadata từng file. Bỏ qua file ẩn và file hỏng. */
    private fun scanFolder(rootPath: String): List<Map<String, Any?>> {
        val root = File(rootPath)
        if (!root.isDirectory) throw IllegalArgumentException("Không đọc được thư mục")

        val songs = ArrayList<Map<String, Any?>>()
        val retriever = MediaMetadataRetriever()
        try {
            root.walkTopDown()
                .onEnter { dir -> !dir.name.startsWith(".") }
                .filter { file ->
                    file.isFile && !file.name.startsWith(".") &&
                        file.extension.lowercase() in audioExtensions
                }
                .forEach { file ->
                    try {
                        retriever.setDataSource(file.absolutePath)
                        val durationMs = retriever
                            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                            ?.toLongOrNull() ?: 0L
                        if (durationMs < MIN_DURATION_MS.toLong()) return@forEach

                        val title = retriever
                            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE)
                            ?.takeIf { it.isNotBlank() } ?: file.nameWithoutExtension
                        val artist = retriever
                            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST)
                            ?: retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUMARTIST)
                            ?: ""
                        val album = retriever
                            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUM) ?: ""
                        val track = retriever
                            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_CD_TRACK_NUMBER)
                            ?.substringBefore('/')?.trim()?.toIntOrNull() ?: 0

                        songs.add(
                            mapOf(
                                "id" to stableId(file.absolutePath),
                                "title" to title,
                                "artist" to artist,
                                "album" to album,
                                // File không có album trong MediaStore: tự tạo id ÂM
                                // để không trùng id thật. Dart sẽ không xin ảnh bìa cho id âm.
                                "albumId" to -(stableId("$album|$artist") + 1),
                                "track" to track,
                                "duration" to durationMs,
                                "dateAdded" to file.lastModified() / 1000,
                                "uri" to Uri.fromFile(file).toString(),
                                "source" to rootPath,
                            )
                        )
                    } catch (e: Exception) {
                        // File hỏng hoặc không đọc được: bỏ qua, không làm hỏng cả lần quét.
                    }
                }
        } finally {
            retriever.release()
        }
        return songs
    }

    /** Id ổn định giữa các lần chạy, dương, bắt đầu từ 1e9 để không đụng id MediaStore. */
    private fun stableId(text: String): Long =
        (text.hashCode().toLong() and 0x7fffffffL) + 1_000_000_000L

    private fun querySongs(): List<Map<String, Any?>> {
        val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        }

        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.TRACK,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.DATE_ADDED,
        )
        val selection =
            "${MediaStore.Audio.Media.IS_MUSIC} != 0 AND ${MediaStore.Audio.Media.DURATION} >= ?"
        val args = arrayOf(MIN_DURATION_MS)
        val sortOrder = "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE ASC"

        val songs = ArrayList<Map<String, Any?>>()
        contentResolver.query(collection, projection, selection, args, sortOrder)?.use { c ->
            val idCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val titleCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val artistCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val albumCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val albumIdCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
            val trackCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media.TRACK)
            val durationCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val dateCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_ADDED)

            while (c.moveToNext()) {
                val id = c.getLong(idCol)
                songs.add(
                    mapOf(
                        "id" to id,
                        "title" to c.getString(titleCol),
                        "artist" to c.getString(artistCol),
                        "album" to c.getString(albumCol),
                        "albumId" to c.getLong(albumIdCol),
                        "track" to c.getInt(trackCol),
                        "duration" to c.getLong(durationCol),
                        "dateAdded" to c.getLong(dateCol),
                        "uri" to ContentUris.withAppendedId(collection, id).toString(),
                    )
                )
            }
        }
        return songs
    }

    private fun loadArtwork(albumId: Long, size: Int): ByteArray? {
        val bitmap = decodeArtwork(albumId, size) ?: return null
        return ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.JPEG, 85, out)
            bitmap.recycle()
            out.toByteArray()
        }
    }

    private fun decodeArtwork(albumId: Long, size: Int): Bitmap? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val uri = ContentUris.withAppendedId(
                MediaStore.Audio.Albums.EXTERNAL_CONTENT_URI,
                albumId,
            )
            return try {
                contentResolver.loadThumbnail(uri, Size(size, size), null)
            } catch (e: Exception) {
                null
            }
        }

        // Android 9 trở xuống: đọc kích thước trước, rồi giải mã có thu nhỏ.
        val uri = ContentUris.withAppendedId(
            Uri.parse("content://media/external/audio/albumart"),
            albumId,
        )
        return try {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            contentResolver.openInputStream(uri)?.use {
                BitmapFactory.decodeStream(it, null, bounds)
            }
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

            var sample = 1
            while (bounds.outWidth / (sample * 2) >= size &&
                bounds.outHeight / (sample * 2) >= size
            ) {
                sample *= 2
            }
            val options = BitmapFactory.Options().apply { inSampleSize = sample }
            contentResolver.openInputStream(uri)?.use {
                BitmapFactory.decodeStream(it, null, options)
            }
        } catch (e: Exception) {
            null
        }
    }
}
