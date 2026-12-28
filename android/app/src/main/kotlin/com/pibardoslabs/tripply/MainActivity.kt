package com.pibardoslabs.tripply

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.exifinterface.media.ExifInterface
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private data class PendingGallerySave(
        val path: String,
        val displayName: String,
        val result: MethodChannel.Result,
    )

    private val locationRequestCode = 701
    private val galleryRequestCode = 702
    private var locationRequest: MethodChannel.Result? = null
    private var gallerySaveRequest: PendingGallerySave? = null
    private val exifExecutor = Executors.newFixedThreadPool(2)
    private val shareExecutor = Executors.newSingleThreadExecutor()
    private val audioExecutor = Executors.newSingleThreadExecutor()
    private val clipExecutor = Executors.newSingleThreadExecutor()
    private val socialExecutor = Executors.newSingleThreadExecutor()
    private val galleryExecutor = Executors.newSingleThreadExecutor()
    private val sharedFiles = ArrayDeque<Uri>()
    private var shareChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        receiveTimeline(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receiveTimeline(intent)
    }

    @Suppress("DEPRECATION")
    private fun receiveTimeline(intent: Intent) {
        if (intent.action != Intent.ACTION_SEND) return
        val uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
        } ?: intent.clipData?.takeIf { it.itemCount == 1 }?.getItemAt(0)?.uri
        if (uri?.scheme != "content") return
        sharedFiles.addLast(uri)
        // Consume the intent so a recreation cannot import the same share twice.
        intent.action = null
        shareChannel?.invokeMethod("timelineShared", null)
    }

    private fun takeSharedTimeline(result: MethodChannel.Result) {
        val uri = sharedFiles.removeFirstOrNull()
        if (uri == null) {
            result.success(null)
            return
        }
        shareExecutor.execute {
            var file: File? = null
            try {
                val temporary = File.createTempFile("timeline-share-", ".json", cacheDir)
                file = temporary
                val stream = contentResolver.openInputStream(uri)
                    ?: throw IllegalStateException("No se pudo abrir la Cronología compartida.")
                stream.use { input -> temporary.outputStream().use { input.copyTo(it) } }
                runOnUiThread { result.success(temporary.absolutePath) }
            } catch (_: Exception) {
                file?.delete()
                runOnUiThread {
                    result.error("shared_timeline", "No se pudo leer la Cronología compartida.", null)
                }
            }
        }
        if (sharedFiles.isNotEmpty()) shareChannel?.invokeMethod("timelineShared", null)
    }

    private fun openTimelineSettings(): Boolean {
        val intents = listOf(
            Intent("com.google.android.gms.location.settings.LOCATION_HISTORY")
                .setPackage("com.google.android.gms"),
            Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS),
            Intent(Settings.ACTION_SETTINGS),
        )
        for (intent in intents) {
            try {
                startActivity(intent)
                return true
            } catch (_: ActivityNotFoundException) {
                // Continue with the next available settings screen.
            } catch (_: SecurityException) {
                // Some Android versions restrict Google settings to system apps.
            }
        }
        return false
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tripply/app_info")
            .setMethodCallHandler { call, result ->
                if (call.method == "getVersion") {
                    result.success(packageManager.getPackageInfo(packageName, 0).versionName)
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tripply/app_icon")
            .setMethodCallHandler { call, result ->
                if (call.method != "getAppIcon") {
                    result.notImplemented()
                } else {
                    result.success(runCatching { appIconPng() }.getOrNull())
                }
            }
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tripply/timeline_share")
        shareChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "takeSharedTimeline" -> takeSharedTimeline(result)
                "openTimelineSettings" -> result.success(openTimelineSettings())
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tripply/photo_metadata")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestLocationAccess" -> requestMediaLocation(result)
                    "readOriginalMetadata" -> {
                        val id = call.argument<String>("id")?.toLongOrNull()
                        if (id == null || !hasMediaLocation()) {
                            result.success(null)
                        } else {
                            exifExecutor.execute {
                                val metadata = readOriginalMetadata(id)
                                runOnUiThread { result.success(metadata) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tripply/video_clip")
            .setMethodCallHandler { call, result ->
                if (call.method != "extract") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val path = call.argument<String>("path")
                val fps = call.argument<Int>("fps") ?: 0
                val maxFrames = call.argument<Int>("maxFrames") ?: 0
                if (path.isNullOrEmpty() || fps !in 1..30 || maxFrames !in 2..30) {
                    result.error("video_clip", "Invalid clip", null)
                    return@setMethodCallHandler
                }
                clipExecutor.execute {
                    try {
                        val frames = extractClip(path, fps, maxFrames)
                        runOnUiThread { result.success(frames) }
                    } catch (error: Exception) {
                        runOnUiThread { result.error("video_clip", error.message, null) }
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tripply/audio_decode")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "decodeToPcm" -> {
                        val path = call.argument<String>("path")
                        val maxSeconds = (call.argument<Number>("maxSeconds") ?: 0).toDouble()
                        if (path.isNullOrEmpty()) {
                            result.error("decode_audio", "Falta la ruta del archivo de audio.", null)
                        } else {
                            audioExecutor.execute {
                                try {
                                    val decoded = decodeAudioToPcm(path, maxSeconds)
                                    runOnUiThread { result.success(decoded) }
                                } catch (error: Exception) {
                                    runOnUiThread {
                                        result.error(
                                            "decode_audio",
                                            error.message ?: "No se pudo leer el archivo de audio.",
                                            null,
                                        )
                                    }
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tripply/social_share")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "availableTargets" -> {
                        result.success(
                            mapOf(
                                "instagram" to isAnyPackageInstalled(instagramPackages()),
                                "tiktok" to isAnyPackageInstalled(tiktokPackages()),
                            ),
                        )
                    }
                    "shareTo" -> {
                        val target = call.argument<String>("target")
                        val path = call.argument<String>("path")
                        if (target.isNullOrEmpty() || path.isNullOrEmpty()) {
                            result.success(false)
                        } else {
                            socialExecutor.execute {
                                val launched = try {
                                    shareVideoToSocialApp(target, path)
                                } catch (_: Exception) {
                                    false
                                }
                                runOnUiThread { result.success(launched) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tripply/video_gallery")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveToGallery" -> {
                        val path = call.argument<String>("path")
                        val displayName = call.argument<String>("displayName")
                            ?: "Tripply_Wrapped.mp4"
                        if (path.isNullOrEmpty()) {
                            result.success(false)
                        } else if (
                            Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
                            checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) !=
                            PackageManager.PERMISSION_GRANTED
                        ) {
                            if (gallerySaveRequest != null) {
                                result.success(false)
                            } else {
                                gallerySaveRequest = PendingGallerySave(path, displayName, result)
                                requestPermissions(
                                    arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                                    galleryRequestCode,
                                )
                            }
                        } else {
                            galleryExecutor.execute {
                                val saved = try {
                                    saveVideoToGallery(path, displayName)
                                } catch (_: Exception) {
                                    false
                                }
                                runOnUiThread { result.success(saved) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun extractClip(path: String, fps: Int, maxFrames: Int): List<ByteArray> {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(path)
            val durationMs = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_DURATION,
            )?.toLongOrNull() ?: return emptyList()
            val frames = mutableListOf<ByteArray>()
            for (index in 0 until maxFrames) {
                val timeUs = index * 1_000_000L / fps
                if (timeUs >= durationMs * 1000) break
                val frame = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                    retriever.getScaledFrameAtTime(
                        timeUs, MediaMetadataRetriever.OPTION_CLOSEST, 640, 640,
                    )
                } else {
                    retriever.getFrameAtTime(timeUs, MediaMetadataRetriever.OPTION_CLOSEST)
                } ?: break
                val scale = 640.0 / maxOf(frame.width, frame.height)
                val thumbnail = if (scale < 1) {
                    Bitmap.createScaledBitmap(
                        frame,
                        maxOf(1, (frame.width * scale).toInt()),
                        maxOf(1, (frame.height * scale).toInt()),
                        true,
                    )
                } else frame
                try {
                    val buffer = ByteArrayOutputStream()
                    if (!thumbnail.compress(Bitmap.CompressFormat.JPEG, 85, buffer)) break
                    frames.add(buffer.toByteArray())
                } finally {
                    if (thumbnail !== frame) thumbnail.recycle()
                    frame.recycle()
                }
            }
            return frames
        } finally {
            retriever.release()
        }
    }

    private fun saveVideoToGallery(path: String, displayName: String): Boolean {
        val source = File(path)
        if (!source.exists()) return false
        val sanitized = displayName.replace('/', '_').replace('\\', '_')
        val fileName = if (sanitized.lowercase().endsWith(".mp4")) {
            sanitized
        } else {
            "$sanitized.mp4"
        }
        val resolver = contentResolver
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Video.Media.DISPLAY_NAME, fileName)
                put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                put(
                    MediaStore.Video.Media.RELATIVE_PATH,
                    Environment.DIRECTORY_MOVIES + "/Tripply",
                )
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
            val collection = MediaStore.Video.Media.getContentUri(
                MediaStore.VOLUME_EXTERNAL_PRIMARY,
            )
            val uri = resolver.insert(collection, values) ?: return false
            return try {
                resolver.openOutputStream(uri)?.use { output ->
                    source.inputStream().use { input -> input.copyTo(output) }
                } ?: throw IllegalStateException("No se pudo abrir el destino.")
                val done = ContentValues().apply {
                    put(MediaStore.Video.Media.IS_PENDING, 0)
                }
                resolver.update(uri, done, null, null)
                true
            } catch (_: Exception) {
                try {
                    resolver.delete(uri, null, null)
                } catch (_: Exception) {
                    // Nothing else to clean up.
                }
                false
            }
        }
        val movies = Environment.getExternalStoragePublicDirectory(
            Environment.DIRECTORY_MOVIES,
        )
        val directory = File(movies, "Tripply")
        if (!directory.exists() && !directory.mkdirs()) return false
        val target = File(directory, fileName)
        return try {
            source.inputStream().use { input ->
                target.outputStream().use { output -> input.copyTo(output) }
            }
            MediaScannerConnection.scanFile(
                this,
                arrayOf(target.absolutePath),
                arrayOf("video/mp4"),
                null,
            )
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun instagramPackages(): List<String> = listOf("com.instagram.android")

    private fun tiktokPackages(): List<String> = listOf(
        "com.zhiliaoapp.musically",
        "com.ss.android.ugc.trill",
        "com.zhiliaoapp.musically.go",
    )

    private fun isAnyPackageInstalled(packages: List<String>): Boolean {
        for (name in packages) {
            try {
                packageManager.getPackageInfo(name, 0)
                return true
            } catch (_: Exception) {
                // Try the next package name.
            }
        }
        return false
    }

    private fun shareVideoToSocialApp(target: String, path: String): Boolean {
        val source = File(path)
        if (!source.exists()) return false
        val packages = when (target) {
            "instagram" -> instagramPackages()
            "tiktok" -> tiktokPackages()
            else -> return false
        }
        val installed = packages.firstOrNull { name ->
            try {
                packageManager.getPackageInfo(name, 0)
                true
            } catch (_: Exception) {
                false
            }
        } ?: return false

        val shareDirectory = File(cacheDir, "wrapped_share").apply { mkdirs() }
        val sharedFile = File(shareDirectory, source.name)
        if (source.canonicalPath != sharedFile.canonicalPath) {
            source.copyTo(sharedFile, overwrite = true)
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", sharedFile)
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "video/mp4"
            putExtra(Intent.EXTRA_STREAM, uri)
            clipData = ClipData.newUri(contentResolver, "wrapped_video", uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            setPackage(installed)
        }
        return try {
            startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }
    }

    private fun decodeAudioToPcm(path: String, maxSeconds: Double): Map<String, Any> {
        val extractor = MediaExtractor()
        var decoder: MediaCodec? = null
        try {
            val file = File(path)
            if (!file.exists()) {
                throw IllegalStateException("No se encontró el archivo de audio.")
            }
            extractor.setDataSource(path)
            var trackIndex = -1
            var trackFormat: MediaFormat? = null
            for (index in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(index)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    trackIndex = index
                    trackFormat = format
                    break
                }
            }
            if (trackIndex < 0 || trackFormat == null) {
                throw IllegalStateException("El archivo no contiene una pista de audio.")
            }
            extractor.selectTrack(trackIndex)
            val mime = trackFormat.getString(MediaFormat.KEY_MIME)
                ?: throw IllegalStateException("El formato de audio no es compatible.")
            var outputRate = trackFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var outputChannels = trackFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            var pcmEncoding = AudioFormat.ENCODING_PCM_16BIT
            var maxBytes = Long.MAX_VALUE

            fun refreshMaxBytes() {
                maxBytes = if (maxSeconds > 0) {
                    (maxSeconds * outputRate * outputChannels * 2).toLong() + 4096L
                } else {
                    Long.MAX_VALUE
                }
            }
            refreshMaxBytes()

            val codec = MediaCodec.createDecoderByType(mime)
            decoder = codec
            codec.configure(trackFormat, null, null, 0)
            codec.start()
            val output = ByteArrayOutputStream()
            val bufferInfo = MediaCodec.BufferInfo()
            var inputDone = false
            var outputDone = false
            val timeoutUs = 10_000L
            while (!outputDone) {
                if (!inputDone) {
                    val inputIndex = codec.dequeueInputBuffer(timeoutUs)
                    if (inputIndex >= 0) {
                        val inputBuffer = codec.getInputBuffer(inputIndex)
                            ?: throw IllegalStateException("No se pudo leer el audio.")
                        val sampleSize = extractor.readSampleData(inputBuffer, 0)
                        if (sampleSize < 0) {
                            codec.queueInputBuffer(
                                inputIndex,
                                0,
                                0,
                                0,
                                MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                            )
                            inputDone = true
                        } else {
                            codec.queueInputBuffer(
                                inputIndex,
                                0,
                                sampleSize,
                                extractor.sampleTime,
                                0,
                            )
                            extractor.advance()
                        }
                    }
                }
                val outputIndex = codec.dequeueOutputBuffer(bufferInfo, timeoutUs)
                when {
                    outputIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        val outputFormat = codec.outputFormat
                        outputRate = outputFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        outputChannels = outputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        pcmEncoding = if (
                            Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
                            outputFormat.containsKey(MediaFormat.KEY_PCM_ENCODING)
                        ) {
                            outputFormat.getInteger(MediaFormat.KEY_PCM_ENCODING)
                        } else {
                            AudioFormat.ENCODING_PCM_16BIT
                        }
                        refreshMaxBytes()
                    }
                    outputIndex >= 0 -> {
                        if (bufferInfo.size > 0) {
                            val outputBuffer = codec.getOutputBuffer(outputIndex)
                                ?: throw IllegalStateException("No se pudo decodificar el audio.")
                            outputBuffer.position(bufferInfo.offset)
                            outputBuffer.limit(bufferInfo.offset + bufferInfo.size)
                            val chunk = ByteArray(bufferInfo.size)
                            outputBuffer.get(chunk)
                            appendPcm16(output, chunk, pcmEncoding)
                        }
                        if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            outputDone = true
                        }
                        codec.releaseOutputBuffer(outputIndex, false)
                        if (output.size().toLong() >= maxBytes) {
                            outputDone = true
                        }
                    }
                }
            }
            val frameSize = outputChannels * 2
            val raw = output.toByteArray()
            val usable = raw.size - (raw.size % frameSize)
            if (usable <= 0) {
                throw IllegalStateException("No se pudo decodificar la canción.")
            }
            val pcm = if (usable == raw.size) raw else raw.copyOf(usable)
            return mapOf(
                "sampleRate" to outputRate,
                "channels" to outputChannels,
                "pcm" to pcm,
            )
        } finally {
            try {
                decoder?.stop()
            } catch (_: Exception) {
                // Decoder may not have started.
            }
            try {
                decoder?.release()
            } catch (_: Exception) {
                // Nothing else to release.
            }
            try {
                extractor.release()
            } catch (_: Exception) {
                // Nothing else to release.
            }
        }
    }

    private fun appendPcm16(
        output: ByteArrayOutputStream,
        chunk: ByteArray,
        encoding: Int,
    ) {
        when (encoding) {
            AudioFormat.ENCODING_PCM_FLOAT -> {
                val input = ByteBuffer.wrap(chunk).order(ByteOrder.LITTLE_ENDIAN)
                val samples = chunk.size / 4
                val converted = ByteBuffer.allocate(samples * 2).order(ByteOrder.LITTLE_ENDIAN)
                for (index in 0 until samples) {
                    val value = input.float.coerceIn(-1f, 1f)
                    converted.putShort((value * 32767f).toInt().toShort())
                }
                output.write(converted.array())
            }
            AudioFormat.ENCODING_PCM_8BIT -> {
                val converted = ByteArray(chunk.size * 2)
                for (index in chunk.indices) {
                    val sample = (chunk[index].toInt() - 128) shl 8
                    converted[index * 2] = (sample and 0xFF).toByte()
                    converted[index * 2 + 1] = ((sample shr 8) and 0xFF).toByte()
                }
                output.write(converted)
            }
            AudioFormat.ENCODING_PCM_16BIT, AudioFormat.ENCODING_DEFAULT -> output.write(chunk)
            else -> throw IllegalStateException("El formato PCM del audio no es compatible.")
        }
    }

    private fun hasMediaLocation(): Boolean = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
        checkSelfPermission(Manifest.permission.ACCESS_MEDIA_LOCATION) == PackageManager.PERMISSION_GRANTED

    private fun appIconPng(): ByteArray {
        val icon = applicationInfo.loadIcon(packageManager)
        val bitmap = Bitmap.createBitmap(192, 192, Bitmap.Config.ARGB_8888)
        try {
            icon.setBounds(0, 0, bitmap.width, bitmap.height)
            icon.draw(Canvas(bitmap))
            val output = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
            return output.toByteArray()
        } finally {
            bitmap.recycle()
        }
    }

    private fun requestMediaLocation(result: MethodChannel.Result) {
        if (hasMediaLocation()) {
            result.success(true)
            return
        }
        if (locationRequest != null) {
            result.error("permission_pending", "Ya se está solicitando permiso de ubicación.", null)
            return
        }
        locationRequest = result
        requestPermissions(arrayOf(Manifest.permission.ACCESS_MEDIA_LOCATION), locationRequestCode)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == locationRequestCode) {
            locationRequest?.success(hasMediaLocation())
            locationRequest = null
        } else if (requestCode == galleryRequestCode) {
            val pending = gallerySaveRequest
            gallerySaveRequest = null
            if (pending != null) {
                if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
                    galleryExecutor.execute {
                        val saved = try {
                            saveVideoToGallery(pending.path, pending.displayName)
                        } catch (_: Exception) {
                            false
                        }
                        runOnUiThread { pending.result.success(saved) }
                    }
                } else {
                    pending.result.success(false)
                }
            }
        }
    }

    private fun readOriginalMetadata(id: Long): Map<String, Any>? {
        val uri = ContentUris.withAppendedId(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id)
        // Request the unredacted original. A few media providers only support
        // the ordinary URI, so also try that when the permission is granted.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val original = runCatching { MediaStore.setRequireOriginal(uri) }.getOrNull()
            return original?.let(::readExif) ?: readExif(uri)
        }
        return readExif(uri)
    }

    private fun readExif(uri: Uri): Map<String, Any>? = try {
        contentResolver.openInputStream(uri)?.use { stream ->
            val exif = ExifInterface(stream)
            val metadata = mutableMapOf<String, Any>()
            exif.latLong?.let { coordinates ->
                metadata["latitude"] = coordinates[0]
                metadata["longitude"] = coordinates[1]
            }
            exif.getAttribute(ExifInterface.TAG_DATETIME_ORIGINAL)?.let {
                metadata["capturedAt"] = it
            }
            exif.getAttribute(ExifInterface.TAG_OFFSET_TIME_ORIGINAL)?.let {
                metadata["offset"] = it
            }
            metadata
        }
    } catch (_: Exception) {
        null
    }

    override fun onDestroy() {
        exifExecutor.shutdown()
        shareExecutor.shutdown()
        audioExecutor.shutdown()
        clipExecutor.shutdown()
        socialExecutor.shutdown()
        galleryExecutor.shutdown()
        shareChannel?.setMethodCallHandler(null)
        super.onDestroy()
    }
}
