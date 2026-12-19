package com.transcriber.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.SynchronousQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

/** User-selected text documents only. No persistent URI grant or audio import. */
internal class TextDocumentChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    private val channel = MethodChannel(messenger, "app/text_document")
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var pending: Request? = null

    init {
        channel.setMethodCallHandler { call, result ->
            val request = when (call.method) {
                "openDictionary" -> openRequest(call.arguments as? Int, result)
                "save" -> saveRequest(call.arguments as? Map<*, *>, result)
                else -> return@setMethodCallHandler result.notImplemented()
            }
            if (pending != null || request == null) result.failed() else choose(request)
        }
    }

    private fun openRequest(limit: Int?, reply: MethodChannel.Result): Request? {
        if (limit == null || limit !in 1..maxRead) return null
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .setType("*/*")
            .putExtra(Intent.EXTRA_MIME_TYPES, dictionaryTypes)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        return Request(intent, reply, limit = limit)
    }

    private fun saveRequest(args: Map<*, *>?, reply: MethodChannel.Result): Request? {
        val text = args?.get("text") as? String
        val name = args?.get("name") as? String
        if (text.isNullOrEmpty() || text.length > maxChars || name !in fileNames) return null
        val intent =
            Intent(Intent.ACTION_CREATE_DOCUMENT)
                .setType(if (name == "Transcriber-Dictionary.csv") "text/csv" else "text/plain")
                .putExtra(Intent.EXTRA_TITLE, name)
                .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        return Request(intent, reply, text = text)
    }

    private fun choose(request: Request) {
        pending = request
        try {
            activity.startActivityForResult(request.intent.addCategory(Intent.CATEGORY_OPENABLE), request.code)
        } catch (_: RuntimeException) {
            pending = null
            request.reply.failed()
        }
    }

    fun handle(code: Int, status: Int, data: Intent?): Boolean {
        val request = pending?.takeIf { it.code == code && it.awaitingChoice }
            ?: return code == saveCode || code == openCode
        request.awaitingChoice = false
        val uri = documentUri(data)
        when {
            status == Activity.RESULT_CANCELED -> {
                pending = null
                request.reply.success(null)
            }
            status != Activity.RESULT_OK || uri == null -> finish(request, null)
            else -> transfer(request, uri)
        }
        return true
    }

    private fun transfer(request: Request, uri: Uri) {
        val timeout = Runnable { finish(request, null) }
        main.postDelayed(timeout, timeoutMillis)
        try {
            worker.execute {
                val value = try {
                    access(request, uri)
                } catch (_: Exception) {
                    null
                }
                main.post {
                    main.removeCallbacks(timeout)
                    finish(request, value)
                }
            }
        } catch (_: RejectedExecutionException) {
            main.removeCallbacks(timeout)
            finish(request, null)
        }
    }

    private fun access(request: Request, uri: Uri): Any {
        val resolver = activity.contentResolver
        val text = request.text
        val mode = if (text == null) Intent.FLAG_GRANT_READ_URI_PERMISSION else Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        check(hasDocumentGrant(activity, uri, mode) && pending === request)
        if (text != null) {
            val stream = checkNotNull(resolver.openOutputStream(uri, "wt"))
            stream.bufferedWriter(Charsets.UTF_8).use { it.write(text) }
            return true
        }
        return checkNotNull(resolver.openInputStream(uri)).use { input ->
            val bytes = ByteArray(request.limit)
            var size = 0
            while (size < bytes.size) {
                check(pending === request)
                val count = input.read(bytes, size, bytes.size - size)
                if (count < 0) break
                check(count > 0)
                size += count
            }
            bytes.copyOf(size)
        }
    }

    private fun finish(request: Request, value: Any?) {
        if (pending !== request) return
        pending = null
        if (value == null) request.reply.failed() else request.reply.success(value)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        main.removeCallbacksAndMessages(null)
        pending?.reply?.failed()
        pending = null
    }

    private fun MethodChannel.Result.failed() = error("document_failed", null, null)

    private class Request(
        val intent: Intent,
        val reply: MethodChannel.Result,
        val text: String? = null,
        val limit: Int = 0,
    ) {
        val code = if (text == null) openCode else saveCode
        var awaitingChoice = true
    }

    private companion object {
        const val saveCode = 0x4701
        const val openCode = 0x4702
        const val timeoutMillis = 30_000L
        const val maxRead = 64 * 1024 + 1
        const val maxChars = 8 * 1024 * 1024
        val dictionaryTypes = arrayOf(
            "text/plain",
            "text/csv",
            "text/comma-separated-values",
            "application/csv",
            "application/vnd.ms-excel",
        )
        val fileNames = setOf("Transcriber.txt", "Transcriber-Dictionary.txt", "Transcriber-Dictionary.csv")
        val worker = ThreadPoolExecutor(0, 1, 15, TimeUnit.SECONDS, SynchronousQueue())
    }
}
