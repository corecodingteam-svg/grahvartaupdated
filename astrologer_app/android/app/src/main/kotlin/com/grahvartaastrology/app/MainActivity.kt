package com.grahvartaastrology.app

import android.Manifest
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Block screenshots, screen recording and screen sharing/casting of app content,
        // and hide the app preview in the recent-apps switcher.
        window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
    }

    // "grahvarta/downloads": save a generated file (e.g. the Payment Report PDF) into the
    // phone's Downloads folder, and open it in the user's PDF viewer.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "grahvarta/downloads").setMethodCallHandler { call, result ->
            when (call.method) {
                "save" -> {
                    val name = call.argument<String>("name") ?: "download.pdf"
                    val bytes = call.argument<ByteArray>("bytes") ?: ByteArray(0)
                    val mime = call.argument<String>("mime") ?: "application/pdf"
                    saveToDownloads(name, bytes, mime, result)
                }
                "open" -> {
                    try {
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(Uri.parse(call.argument<String>("ref")), call.argument<String>("mime") ?: "application/pdf")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false) // no PDF viewer installed; the file is still in Downloads
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun saveToDownloads(name: String, bytes: ByteArray, mime: String, result: MethodChannel.Result) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                // Android 10+: MediaStore, no storage permission needed
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, name)
                    put(MediaStore.Downloads.MIME_TYPE, mime)
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                val resolver = contentResolver
                val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                    ?: return result.error("save_failed", "Could not create the file", null)
                resolver.openOutputStream(uri)?.use { it.write(bytes) }
                values.clear()
                values.put(MediaStore.Downloads.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                result.success(uri.toString())
            } else {
                // Android 7–9: public Downloads folder, needs the storage permission
                if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
                    return result.error("permission", "Storage permission needed", null)
                }
                val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
                dir.mkdirs()
                var file = File(dir, name)
                var i = 1
                while (file.exists()) file = File(dir, name.replace(".pdf", " ($i).pdf")).also { i++ }
                file.writeBytes(bytes)
                MediaScannerConnection.scanFile(this, arrayOf(file.absolutePath), arrayOf(mime)) { _, uri ->
                    runOnUiThread { result.success(uri?.toString() ?: Uri.fromFile(file).toString()) }
                }
            }
        } catch (e: Exception) {
            result.error("save_failed", e.message, null)
        }
    }
}
