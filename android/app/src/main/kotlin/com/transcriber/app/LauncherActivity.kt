package com.transcriber.app

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.os.Bundle

/** Separate the lifetime of the app task from the currently enabled icon. */
class LauncherActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Build a fresh intent. Launcher aliases never forward external data or grants.
        val main = ComponentName(this, MainActivity::class.java)
        startActivity(Intent.makeMainActivity(main).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        finish()
    }
}
