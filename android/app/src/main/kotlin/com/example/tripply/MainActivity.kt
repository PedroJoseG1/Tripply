package com.example.tripply

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.provider.Settings
import androidx.exifinterface.media.ExifInterface
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val locationRequestCode = 701
    private var locationRequest: MethodChannel.Result? = null
    private val exifExecutor = Executors.newFixedThreadPool(2)
    private val shareExecutor = Executors.newSingleThreadExecutor()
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
    }

    private fun hasMediaLocation(): Boolean = Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
        checkSelfPermission(Manifest.permission.ACCESS_MEDIA_LOCATION) == PackageManager.PERMISSION_GRANTED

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
        shareChannel?.setMethodCallHandler(null)
        super.onDestroy()
    }
}
