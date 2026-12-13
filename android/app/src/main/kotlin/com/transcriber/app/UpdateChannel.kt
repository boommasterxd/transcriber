package com.transcriber.app

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.os.UserManager
import android.provider.Settings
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
    private val installer = UpdateInstaller(activity.applicationContext)
    private var session = -1
    private var pending: MethodChannel.Result? = null
    private var detached = false

    init {
        channel.setMethodCallHandler(::handle)
        worker.execute { runCatching { installer.prune() } }
        UpdateDownloadService.prune(activity.applicationContext)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startupAllowed" -> result.success(startupAllowed)
            "supported" -> worker.execute {
                result.success(runCatching { UpdateArchive.supported(activity) }.getOrDefault(false))
            }
            "source" -> openSettings(result)
            "download" -> download(call, result)
            "transfer", "cancel" -> UpdateDownloadService.status(activity.applicationContext, call.method == "cancel") {
                it.fold(result::success) { result.error("storage", null, null) }
            }
            "verify", "access", "install" -> prepare(call, result)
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

    private fun openSettings(result: MethodChannel.Result) {
        try {
            check(activity.hasWindowFocus() && !blocked())
            val uri = Uri.parse("package:${activity.packageName}")
            activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, uri))
            result.success(null)
        } catch (_: RuntimeException) {
            result.error("blocked", null, null)
        }
    }

    private fun blocked(): Boolean {
        val users = activity.getSystemService(UserManager::class.java)
        return users.hasUserRestriction(UserManager.DISALLOW_INSTALL_UNKNOWN_SOURCES) ||
            (
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
                    users.hasUserRestriction(UserManager.DISALLOW_INSTALL_UNKNOWN_SOURCES_GLOBALLY)
                )
    }

    private fun prepare(call: MethodCall, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("install", null, null)
            return
        }
        pending = result
        worker.execute {
            var failure = "invalid"
            try {
                val archive = UpdateArchive(
                    requireNotNull(call.argument("version")),
                    requireNotNull(call.argument("hash")),
                    requireNotNull(call.argument<Int>("bytes")).toLong(),
                )
                // Refreshing source permission for an already verified APK never stages it.
                val file = if (call.method == "access") {
                    UpdateCache(activity.cacheDir).apk(archive.digest).also {
                        require(it.isFile && it.length() == archive.bytes)
                    }
                } else {
                    archive.verify(activity)
                }
                failure = "blocked"
                check(!blocked())
                val granted = activity.packageManager.canRequestPackageInstalls()
                if (call.method != "install" || !granted) {
                    activity.runOnUiThread { finish(if (granted) "ready" else "permission") }
                } else {
                    failure = "install"
                    val id = installer.stage(archive, file)
                    activity.runOnUiThread { submit(id) }
                }
            } catch (_: Exception) {
                val code = failure
                activity.runOnUiThread { finish(error = code) }
            }
        }
    }

    private fun submit(id: Int) {
        session = id
        if (detached || !activity.hasWindowFocus()) {
            finish(error = "cancelled")
            return
        }
        try {
            val callback = UpdateResultReceiver.sender(activity, id, ::onStatus)
            installer.commit(id, callback)
        } catch (_: Exception) {
            finish(error = "install")
        }
    }

    private fun onStatus(status: Int, confirmation: Intent?) {
        when (status) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> confirm(confirmation)
            PackageInstaller.STATUS_SUCCESS -> finish("installed")
            PackageInstaller.STATUS_FAILURE_BLOCKED -> finish(error = "blocked")
            PackageInstaller.STATUS_FAILURE_ABORTED -> finish(error = "cancelled")
            else -> finish(error = "install")
        }
    }

    private fun confirm(confirmation: Intent?) {
        try {
            check(activity.hasWindowFocus() && !detached)
            activity.startActivity(requireNotNull(confirmation))
        } catch (_: RuntimeException) {
            finish(error = "install")
        }
    }

    private fun finish(status: String? = null, error: String? = null) {
        val active = session
        session = -1
        UpdateResultReceiver.release(active)
        if (error != null && active >= 0) installer.abandon(active)
        if (!detached) {
            if (error != null) pending?.error(error, null, null) else pending?.success(status)
        }
        pending = null
    }

    fun dispose() {
        detached = true
        finish(error = "cancelled")
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }
}
