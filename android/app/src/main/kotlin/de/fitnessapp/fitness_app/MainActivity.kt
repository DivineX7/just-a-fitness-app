package de.fitnessapp.fitness_app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream

class MainActivity : FlutterActivity() {
    private var documentsChannel: MethodChannel? = null
    private var pendingDocument: DocumentRequest? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        documentsChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "de.fitnessapp.fitness_app/backup_documents",
        ).apply {
            setMethodCallHandler(::pickDocument)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        documentsChannel?.setMethodCallHandler(null)
        documentsChannel = null
        val request = pendingDocument
        pendingDocument = null
        if (request != null && !request.transferring) removeTemporaryDocument(request.file)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    @Suppress("DEPRECATION")
    private fun pickDocument(call: MethodCall, result: MethodChannel.Result) {
        val saving = when (call.method) {
            "save" -> true
            "open" -> false
            else -> {
                result.notImplemented()
                return
            }
        }
        if (pendingDocument != null) {
            result.error("busy", "Ein Dateidialog ist bereits geöffnet.", null)
            return
        }
        val file = temporaryDocument(call.argument<String>("path"))
        if (file == null || (saving && !file.isFile)) {
            result.error("invalid_file", "Die lokale Sicherungsdatei ist nicht verfügbar.", null)
            return
        }
        val action = if (saving) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT
        val intent = Intent(action).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            putExtra(Intent.EXTRA_LOCAL_ONLY, true)
            type = if (saving) "application/octet-stream" else "*/*"
            if (saving) putExtra(
                Intent.EXTRA_TITLE,
                call.argument<String>("name") ?: "Fitness.fitnessbackup",
            )
        }
        pendingDocument = DocumentRequest(file, saving, result)
        try {
            startActivityForResult(intent, BACKUP_REQUEST_CODE)
        } catch (_: ActivityNotFoundException) {
            pendingDocument = null
            result.error("unavailable", "Die Android-Dateiauswahl ist nicht verfügbar.", null)
        } catch (_: SecurityException) {
            pendingDocument = null
            result.error("permission", "Die Android-Dateiauswahl konnte nicht geöffnet werden.", null)
        }
    }

    @Suppress("DEPRECATION", "OVERRIDE_DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != BACKUP_REQUEST_CODE) return
        val request = pendingDocument ?: return
        if (resultCode != Activity.RESULT_OK) {
            pendingDocument = null
            request.result.success(false)
            return
        }
        val uri = data?.data
        if (uri == null || uri.scheme != ContentResolver.SCHEME_CONTENT) {
            pendingDocument = null
            request.result.error("invalid_document", "Android hat keine Datei zurückgegeben.", null)
            return
        }

        request.transferring = true
        Thread({
            val failure = try {
                transferDocument(request, uri)
                null
            } catch (_: BackupTooLargeException) {
                "too_large" to "Die Sicherungsdatei ist zu groß. Maximal 96 MB sind möglich."
            } catch (_: Exception) {
                "file_error" to if (request.saving) {
                    "Die Sicherungsdatei konnte nicht gespeichert werden."
                } else {
                    "Die Sicherungsdatei konnte nicht gelesen werden."
                }
            }
            runOnUiThread {
                if (pendingDocument !== request) {
                    removeTemporaryDocument(request.file)
                } else {
                    pendingDocument = null
                    if (failure == null) request.result.success(true)
                    else request.result.error(failure.first, failure.second, null)
                }
            }
        }, "fitness-backup-document").start()
    }

    private fun transferDocument(request: DocumentRequest, uri: Uri) {
        if (request.saving) {
            if (request.file.length() > MAX_BACKUP_BYTES) throw BackupTooLargeException()
            request.file.inputStream().use { input ->
                val destination = contentResolver.openOutputStream(uri, "wt")
                    ?: throw IOException("No output stream")
                destination.use { output -> copyBounded(input, output) }
            }
        } else {
            val source = contentResolver.openInputStream(uri) ?: throw IOException("No input stream")
            source.use { input ->
                request.file.outputStream().use { output -> copyBounded(input, output) }
            }
        }
    }

    private fun copyBounded(input: InputStream, output: OutputStream) {
        val buffer = ByteArray(64 * 1024)
        var total = 0L
        while (true) {
            val read = input.read(buffer)
            if (read < 0) break
            total += read
            if (total > MAX_BACKUP_BYTES) throw BackupTooLargeException()
            output.write(buffer, 0, read)
        }
    }

    private fun temporaryDocument(path: String?): File? {
        if (path == null) return null
        return try {
            val file = File(path).canonicalFile
            val directory = file.parentFile
            file.takeIf {
                it.name == "document.fitnessbackup" &&
                    directory != null && directory.isDirectory &&
                    directory.name.startsWith("fitness-backup-") &&
                    directory.parentFile == cacheDir.canonicalFile
            }
        } catch (_: IOException) {
            null
        }
    }

    private fun removeTemporaryDocument(file: File) {
        file.delete()
        file.parentFile?.delete()
    }

    private data class DocumentRequest(
        val file: File,
        val saving: Boolean,
        val result: MethodChannel.Result,
        var transferring: Boolean = false,
    )

    private class BackupTooLargeException : IOException()

    private companion object {
        const val BACKUP_REQUEST_CODE = 0x4642
        const val MAX_BACKUP_BYTES = 96L * 1024 * 1024
    }
}
