package com.example.tripply

import android.Manifest
import android.content.ContentUris
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import androidx.exifinterface.media.ExifInterface
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val locationRequestCode = 701
    private var locationRequest: MethodChannel.Result? = null
    private val exifExecutor = Executors.newFixedThreadPool(2)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
        super.onDestroy()
    }
}
