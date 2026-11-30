package com.example.micro_lending_app

import android.Manifest
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var pendingWrite: MethodChannel.Result? = null
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, NetworkStreamHandler.CHANNEL)
            .setStreamHandler(NetworkStreamHandler(applicationContext))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // "granted", "denied" or "blocked" (Don't ask again)
                    "ensureWriteAccess" -> ensureWriteAccess(result)
                    "saveToDownloads" -> saveToDownloads(
                        source = call.argument<String>("source")!!,
                        folder = call.argument<String>("folder")!!,
                        name = call.argument<String>("name")!!,
                        mime = call.argument<String>("mime") ?: "application/octet-stream",
                        result = result,
                    )
                    "openAppSettings" -> {
                        startActivity(
                            Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.fromParts("package", packageName, null),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        )
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Copies [source] (a private app file) into Download/[folder]/ and returns
     * where it went, e.g. "Download/Lending Docs/2026-11-25/report (1).pdf".
     *
     * Android 10+: MediaStore, no permission. Android picks a free name, and
     * the file stays the app's own even after a reinstall. Android 9: a plain
     * copy (needs WRITE_EXTERNAL_STORAGE, asked for by ensureWriteAccess).
     */
    private fun saveToDownloads(
        source: String,
        folder: String,
        name: String,
        mime: String,
        result: MethodChannel.Result,
    ) {
        io.execute {
            try {
                val saved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    saveWithMediaStore(File(source), folder, name, mime)
                } else {
                    saveByPath(File(source), folder, name)
                }
                main.post { result.success(saved) }
            } catch (e: Exception) {
                main.post { result.error("SAVE_FAILED", e.message, null) }
            }
        }
    }

    private fun saveWithMediaStore(source: File, folder: String, name: String, mime: String): String {
        val resolver = contentResolver
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/$folder")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("Could not create the file in Downloads")
        try {
            resolver.openOutputStream(uri)!!.use { out ->
                FileInputStream(source).use { it.copyTo(out) }
            }
            resolver.update(
                uri,
                ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) },
                null,
                null,
            )
        } catch (e: Exception) {
            resolver.delete(uri, null, null) // no half-written file left behind
            throw e
        }
        // the name Android actually used (it adds " (1)" when taken)
        val finalName = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { c -> if (c.moveToFirst()) c.getString(0) else null } ?: name
        return "${Environment.DIRECTORY_DOWNLOADS}/$folder/$finalName"
    }

    @Suppress("DEPRECATION") // the only way on Android 9 and older
    private fun saveByPath(source: File, folder: String, name: String): String {
        val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), folder)
        dir.mkdirs()
        val dot = name.lastIndexOf('.')
        val stem = if (dot > 0) name.substring(0, dot) else name
        val ext = if (dot > 0) name.substring(dot) else ""
        var target = File(dir, name)
        var n = 1
        while (target.exists()) target = File(dir, "$stem (${n++})$ext")
        source.copyTo(target)
        MediaScannerConnection.scanFile(this, arrayOf(target.absolutePath), null, null)
        return "${Environment.DIRECTORY_DOWNLOADS}/$folder/${target.name}"
    }

    /** Android 10+ needs nothing. Android 9 asks once; after "Don't ask
     *  again" it answers "blocked" so the app can offer Settings instead. */
    private fun ensureWriteAccess(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            result.success("granted")
            return
        }
        val permission = Manifest.permission.WRITE_EXTERNAL_STORAGE
        if (checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) {
            result.success("granted")
            return
        }
        val prefs = getSharedPreferences("thavanai_permissions", MODE_PRIVATE)
        if (prefs.getBoolean(ASKED, false) && !shouldShowRequestPermissionRationale(permission)) {
            result.success("blocked") // asked before and Android won't show the prompt
            return
        }
        if (pendingWrite != null) {
            result.error("BUSY", "A storage permission request is already open", null)
            return
        }
        prefs.edit().putBoolean(ASKED, true).apply()
        pendingWrite = result
        requestPermissions(arrayOf(permission), REQUEST_WRITE)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_WRITE) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        val answer = when {
            granted -> "granted"
            !shouldShowRequestPermissionRationale(Manifest.permission.WRITE_EXTERNAL_STORAGE) -> "blocked"
            else -> "denied"
        }
        pendingWrite?.success(answer)
        pendingWrite = null
    }

    companion object {
        private const val CHANNEL = "thavanai/storage"
        private const val REQUEST_WRITE = 4107
        private const val ASKED = "asked_write_storage"
    }
}
