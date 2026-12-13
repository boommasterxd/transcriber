package com.transcriber.app

import android.content.Context
import android.content.IntentSender
import android.content.pm.PackageInstaller
import android.os.Build
import java.io.File

/** All file, digest, signing and session I/O runs on the channel worker. */
internal class UpdateInstaller(private val context: Context) {
    private val installer get() = context.packageManager.packageInstaller

    fun stage(archive: UpdateArchive, file: File): Int {
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(context.packageName)
        params.setSize(archive.bytes)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_REQUIRED)
        }
        val id = installer.createSession(params)
        var staged = false
        try {
            installer.openSession(id).use { session ->
                session.openWrite("base.apk", 0, archive.bytes).use { stream ->
                    archive.verifyStream(file, stream)
                    session.fsync(stream)
                }
            }
            staged = true
            return id
        } finally {
            if (!staged) abandon(id)
        }
    }

    fun commit(id: Int, receiver: IntentSender) {
        installer.openSession(id).use { it.commit(receiver) }
    }

    fun abandon(id: Int) {
        runCatching { installer.abandonSession(id) }
    }

    fun prune() {
        val now = System.currentTimeMillis()
        val day = java.util.concurrent.TimeUnit.DAYS.toMillis(1)
        installer.mySessions.filter { Build.VERSION.SDK_INT < Build.VERSION_CODES.R || it.createdMillis < now - day }
            .forEach { abandon(it.sessionId) }
    }
}
