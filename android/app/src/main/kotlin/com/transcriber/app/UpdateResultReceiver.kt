package com.transcriber.app

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentSender
import android.content.pm.PackageInstaller
import android.os.Build
import androidx.core.content.IntentCompat

/** Only Android's installer receives this explicit callback to the private receiver. */
class UpdateResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1)
        if (id < 0 || id != activeSession || intent.action != action(id)) return
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        val confirmation = if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            IntentCompat.getParcelableExtra(intent, Intent.EXTRA_INTENT, Intent::class.java)
        } else {
            null
        }
        val handler = onResult
        if (status != PackageInstaller.STATUS_PENDING_USER_ACTION) release(id)
        handler?.invoke(status, confirmation)
    }

    companion object {
        private var activeSession = -1
        private var onResult: ((Int, Intent?) -> Unit)? = null

        private fun action(id: Int) = "com.transcriber.app.UPDATE.$id"

        internal fun sender(context: Context, id: Int, handler: (Int, Intent?) -> Unit): IntentSender {
            check(activeSession == -1)
            val intent = Intent(context, UpdateResultReceiver::class.java).setAction(action(id))
            val mutable = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
            val callback = PendingIntent.getBroadcast(context, id, intent, mutable or PendingIntent.FLAG_UPDATE_CURRENT)
            activeSession = id
            onResult = handler
            return callback.intentSender
        }

        internal fun release(id: Int) {
            if (activeSession != id) return
            activeSession = -1
            onResult = null
        }
    }
}
