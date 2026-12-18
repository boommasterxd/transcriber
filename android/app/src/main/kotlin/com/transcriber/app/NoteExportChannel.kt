package com.transcriber.app

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/** Only the system picker chooses the destination. Never include note text in an intent. */
class NoteExportChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    private val channel = MethodChannel(messenger, "app/note_export")
    private var pending: Export? = null

    init {
        channel.setMethodCallHandler { call, result ->
            val text = call.arguments as? String
            when {
                call.method != "save" -> result.notImplemented()
                pending != null || text.isNullOrEmpty() || text.length > maxChars -> result.failed()
                else -> choose(Export(text, result))
            }
        }
    }

    private fun choose(export: Export) {
        pending = export
        val intent =
            Intent(Intent.ACTION_CREATE_DOCUMENT)
                .addCategory(Intent.CATEGORY_OPENABLE)
                .setType("text/plain")
                .putExtra(Intent.EXTRA_TITLE, "Transcriber.txt")
        try {
            activity.startActivityForResult(intent, request)
        } catch (_: RuntimeException) {
            pending = null
            export.reply.failed()
        }
    }

    fun handle(code: Int, status: Int, data: Intent?): Boolean {
        if (code != request) return false
        val export = pending
        pending = null
        val uri = data?.data
        when {
            export == null -> Unit
            status == Activity.RESULT_CANCELED -> export.reply.success(false)
            status != Activity.RESULT_OK || uri == null || uri.scheme != ContentResolver.SCHEME_CONTENT ->
                export.reply.failed()
            else ->
                thread(name = "NoteExport") {
                    try {
                        val stream = checkNotNull(activity.contentResolver.openOutputStream(uri, "wt"))
                        stream.bufferedWriter(Charsets.UTF_8).use { it.write(export.text) }
                        export.reply.success(true)
                    } catch (_: Exception) {
                        export.reply.failed()
                    }
                }
        }
        return true
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        pending?.reply?.failed()
        pending = null
    }

    private fun MethodChannel.Result.failed() = error("export_failed", null, null)

    private data class Export(val text: String, val reply: MethodChannel.Result)

    private companion object {
        const val request = 0x4701
        const val maxChars = 8 * 1024 * 1024
    }
}
