package com.transcriber.app

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.BadParcelableException
import android.os.Process

/** Accept exactly one document from the system chooser. */
internal fun documentUri(data: Intent?): Uri? = try {
    val uri = data?.data
    val clip = data?.clipData
    uri?.takeIf {
        it.scheme == ContentResolver.SCHEME_CONTENT && !it.authority.isNullOrBlank() &&
            (clip == null || (clip.itemCount == 1 && clip.getItemAt(0).uri == it))
    }
} catch (_: BadParcelableException) {
    null
}

internal fun hasDocumentGrant(context: Context, uri: Uri, mode: Int): Boolean {
    val authority = uri.authority?.substringAfter('@') ?: return false
    return try {
        val granted = context.checkUriPermission(
            uri,
            Process.myPid(),
            Process.myUid(),
            mode,
        ) == PackageManager.PERMISSION_GRANTED
        granted && context.packageManager.resolveContentProvider(authority, 0)?.packageName?.let {
            it != context.packageName
        } == true
    } catch (_: SecurityException) {
        false
    }
}
