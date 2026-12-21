package com.transcriber.app

import android.app.Activity
import android.app.DownloadManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Registered by the main activity only. No installer is launched from the background. */
internal class UpdateChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
    private val startupAllowed: Boolean,
) {
    private val channel = MethodChannel(messenger, "app/updates")
    private val worker = Executors.newSingleThreadExecutor()
    private var selection: UpdateArchive? = null
    private var pending: MethodChannel.Result? = null
    private var detached = false

    init {
        channel.setMethodCallHandler(::handle)
        UpdateDownloadService.prune(activity.applicationContext)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startupAllowed" -> result.success(startupAllowed)
            "supported" -> worker.execute {
                result.success(runCatching { UpdateArchive.supported(activity) }.getOrDefault(false))
            }
            "downloads" -> openDownloads(result)
            "download" -> download(call, result)
            "transfer", "cancel" -> UpdateDownloadService.status(activity.applicationContext, call.method == "cancel") {
                it.fold(result::success) { result.error("storage", null, null) }
            }
            "verify", "save" -> prepare(call, result)
            else -> result.notImplemented()
        }
    }

    private fun download(call: MethodCall, result: MethodChannel.Result) {
        try {
            check(activity.hasWindowFocus() && !detached && pending == null)
            val target = UpdateTarget(
                requireNotNull(call.argument("version")),
                requireNotNull(call.argument<Number>("bytes")).toLong(),
                requireNotNull(call.argument<Number>("published")).toLong(),
                requireNotNull(call.argument("notes")),
                call.argument("hash"),
            )
            UpdateDownloadService.start(activity.applicationContext, target)
            result.success(null)
        } catch (_: IllegalArgumentException) {
            result.error("invalid", null, null)
        } catch (_: RuntimeException) {
            result.error("blocked", null, null)
        }
    }

    private fun openDownloads(result: MethodChannel.Result) {
        try {
            check(activity.hasWindowFocus() && !detached)
            showDownloadFolder()
            result.success(null)
        } catch (_: RuntimeException) {
            result.error("downloads", null, null)
        }
    }

    private fun showDownloadFolder() {
        // Ask the user's directory handler without granting access to other downloads.
        val folder = DocumentsContract.buildDocumentUri(
            "com.android.externalstorage.documents",
            "primary:${Environment.DIRECTORY_DOWNLOADS}",
        )
        val view = Intent(Intent.ACTION_VIEW).setDataAndType(folder, DocumentsContract.Document.MIME_TYPE_DIR)
        val fallback = Intent(DownloadManager.ACTION_VIEW_DOWNLOADS)
        try {
            activity.startActivity(view)
        } catch (_: ActivityNotFoundException) {
            activity.startActivity(fallback)
        } catch (_: SecurityException) {
            activity.startActivity(fallback)
        }
    }

    private fun prepare(call: MethodCall, result: MethodChannel.Result) {
        val save = call.method == "save"
        val missingFocus = save && !activity.hasWindowFocus()
        if (pending != null || detached || missingFocus) {
            result.error("storage", null, null)
            return
        }
        pending = result
        try {
            val archive = UpdateArchive(
                requireNotNull(call.argument("version")),
                requireNotNull(call.argument("hash")),
                requireNotNull(call.argument<Number>("bytes")).toLong(),
            )
            if (save && Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                selection = archive
                activity.startActivityForResult(UpdateExport.picker(archive), saveCode)
            } else {
                process(archive, save)
            }
        } catch (_: IllegalArgumentException) {
            finish(error = "invalid")
        } catch (_: RuntimeException) {
            finish(error = "storage")
        }
    }

    fun handleSave(code: Int, status: Int, data: Intent?): Boolean {
        if (code != saveCode) return false
        val archive = selection
        selection = null
        val uri = data?.data
        when {
            archive == null -> Unit
            status == Activity.RESULT_CANCELED -> finish()
            status == Activity.RESULT_OK && uri?.scheme == "content" -> process(archive, true, uri)
            else -> finish(error = "storage")
        }
        return true
    }

    private fun process(archive: UpdateArchive, save: Boolean, uri: Uri? = null) {
        val context = activity.applicationContext
        worker.execute {
            var failure = "invalid"
            try {
                val file = archive.verify(context)
                failure = "storage"
                val value = when {
                    save -> UpdateExport(context.contentResolver, archive, file).save(uri)
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q -> "downloads"
                    else -> "picker"
                }
                activity.runOnUiThread { finish(value) }
            } catch (_: java.io.IOException) {
                activity.runOnUiThread { finish(error = failure) }
            } catch (_: android.content.pm.PackageManager.NameNotFoundException) {
                activity.runOnUiThread { finish(error = failure) }
            } catch (_: RuntimeException) {
                activity.runOnUiThread { finish(error = failure) }
            }
        }
    }

    private fun finish(value: String? = null, error: String? = null) {
        selection = null
        val result = pending ?: return
        pending = null
        if (error == null) result.success(value) else result.error(error, null, null)
    }

    fun dispose() {
        detached = true
        pending = null
        selection = null
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }

    private companion object {
        const val saveCode = 0x4703
    }
}
