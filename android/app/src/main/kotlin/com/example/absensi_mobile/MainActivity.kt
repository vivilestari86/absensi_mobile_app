package com.example.absensi_mobile

import android.content.ContentValues
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val downloadsChannel = "absensi_mobile/downloads"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            downloadsChannel
        ).setMethodCallHandler { call, result ->
            if (call.method != "saveAndOpenPdf" && call.method != "savePdf") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val filename = call.argument<String>("filename") ?: "daftar-hadir.pdf"
            val bytes = call.argument<ByteArray>("bytes")

            if (bytes == null || bytes.isEmpty()) {
                result.error("EMPTY_FILE", "File PDF kosong.", null)
                return@setMethodCallHandler
            }

            try {
                val saved = savePdfToDownloads(filename, bytes)
                if (call.method == "saveAndOpenPdf") {
                    openPdf(saved.first)
                }
                result.success(saved.second)
            } catch (error: Exception) {
                result.error("SAVE_PDF_FAILED", error.message, null)
            }
        }
    }

    private fun savePdfToDownloads(filename: String, bytes: ByteArray): Pair<Uri, String> {
        val safeFilename = filename
            .replace(Regex("[\\\\/:*?\"<>|]"), "-")
            .ifBlank { "daftar-hadir.pdf" }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, safeFilename)
                put(MediaStore.Downloads.MIME_TYPE, "application/pdf")
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }

            val uri = contentResolver.insert(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                values
            ) ?: throw IllegalStateException("Tidak bisa membuat file di Downloads.")

            contentResolver.openOutputStream(uri)?.use { output ->
                output.write(bytes)
            } ?: throw IllegalStateException("Tidak bisa menulis file PDF.")

            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)

            return Pair(uri, "Downloads/$safeFilename")
        }

        val downloadsDir = Environment.getExternalStoragePublicDirectory(
            Environment.DIRECTORY_DOWNLOADS
        )
        if (!downloadsDir.exists()) downloadsDir.mkdirs()

        val file = File(downloadsDir, safeFilename)
        file.writeBytes(bytes)

        return Pair(Uri.fromFile(file), file.absolutePath)
    }

    private fun openPdf(uri: Uri) {
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/pdf")
            clipData = ClipData.newUri(contentResolver, "PDF", uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        val chooser = Intent.createChooser(intent, "Buka PDF dengan").apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }

        if (intent.resolveActivity(packageManager) != null) {
            startActivity(chooser)
        }
    }
}
