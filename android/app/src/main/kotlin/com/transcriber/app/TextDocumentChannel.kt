package com.transcriber.app

import android.app.Activity
import android.content.Intent
import android.content.res.AssetFileDescriptor
import android.net.Uri
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.InputStream
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

/** User-selected text documents only. No persistent URI grant or audio import. */
internal class TextDocumentChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    private val channel = MethodChannel(messenger, "app/text_document")
    private val transfers = DocumentTransfers(activity)

    private var pending: Request? = null

    init {
        channel.setMethodCallHandler { call, result ->
            val request = when (call.method) {
                "openDictionary" -> openRequest(call.arguments as? Int, result)
                "save" -> saveRequest(call.arguments as? Map<*, *>, result)
                else -> return@setMethodCallHandler result.notImplemented()
            }
            if (pending != null || transfers.busy || request == null) result.failed() else choose(request)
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
            else -> transfers.start(request, uri) { finish(request, it) }
        }
        return true
    }

    private fun finish(request: Request, value: Any?) {
        if (pending !== request) return
        pending = null
        if (value == null) request.reply.failed() else request.reply.success(value)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        val request = pending ?: return
        transfers.cancel(request)
        finish(request, null)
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

    private class DocumentTransfers(private val activity: Activity) {
        private val main = Handler(Looper.getMainLooper())

        val busy: Boolean
            get() = transfers.size >= slots || transfers.any { !it.cancelled }

        fun start(request: Request, uri: Uri, onComplete: (Any?) -> Unit) {
            if (busy || transfers.any { it.uri == uri }) {
                onComplete(null)
                return
            }
            val timeout = Runnable {
                cancel(request)
                onComplete(null)
            }
            val transfer = Transfer(request, timeout, uri)
            transfers.add(transfer)
            try {
                worker.execute { runTransfer(transfer, uri, onComplete) }
            } catch (_: RejectedExecutionException) {
                transfers.remove(transfer)
                onComplete(null)
                return
            }
            main.postDelayed(timeout, timeoutMillis)
        }

        fun cancel(request: Request) {
            val transfer = transfers.find { it.request === request && !it.cancelled } ?: return
            main.removeCallbacks(transfer.timeout)
            transfer.cancelled = true
            cleanupWorker.execute { runCancellation(transfer) }
        }

        private fun runTransfer(transfer: Transfer, uri: Uri, onComplete: (Any?) -> Unit) {
            val value = try {
                access(transfer, uri)
            } catch (_: Exception) {
                null
            }
            main.post {
                main.removeCallbacks(transfer.timeout)
                transfer.workFinished = true
                releaseTransfer(transfer)
                if (!transfer.cancelled) onComplete(value)
            }
        }

        private fun runCancellation(transfer: Transfer) {
            try {
                transfer.cancelAccess()
            } catch (_: Exception) {
                // A provider can fail during cancellation as well as during transfer.
            } finally {
                main.post {
                    transfer.cleanupFinished = true
                    releaseTransfer(transfer)
                }
            }
        }

        private fun releaseTransfer(transfer: Transfer) {
            if (transfer.workFinished && (!transfer.cancelled || transfer.cleanupFinished)) {
                transfers.remove(transfer)
            }
        }

        private fun access(transfer: Transfer, uri: Uri): Any {
            val resolver = activity.contentResolver
            val request = transfer.request
            val text = request.text
            val grant =
                if (text == null) Intent.FLAG_GRANT_READ_URI_PERMISSION else Intent.FLAG_GRANT_WRITE_URI_PERMISSION
            transfer.checkActive()
            check(hasDocumentGrant(activity, uri, grant))
            transfer.checkActive()
            val mode = if (text == null) "r" else "wt"
            val opened = checkNotNull(resolver.openAssetFileDescriptor(uri, mode, transfer.signal))
            try {
                val descriptor = transfer.attach(opened)
                if (text == null) {
                    return descriptor.createInputStream().use { readDictionary(transfer, it, request.limit) }
                }
                descriptor.createOutputStream().bufferedWriter(Charsets.UTF_8).use { it.write(text) }
                return true
            } finally {
                transfer.closeDescriptor()
            }
        }

        private fun readDictionary(transfer: Transfer, input: InputStream, limit: Int): ByteArray {
            val bytes = ByteArray(limit)
            var size = 0
            while (size < bytes.size) {
                transfer.checkActive()
                val count = input.read(bytes, size, bytes.size - size)
                if (count < 0) break
                check(count > 0)
                size += count
            }
            return bytes.copyOf(size)
        }

        private companion object {
            const val timeoutMillis = 30_000L

            // Reserve one slot for a different document if a provider ignores cancellation.
            // Main-thread ownership keeps the backlog bounded across activity restarts.
            const val slots = 2
            const val idleSeconds = 15L
            val transfers = mutableSetOf<Transfer>()
            val worker = pool()
            val cleanupWorker = pool()

            private fun pool() =
                ThreadPoolExecutor(slots, slots, idleSeconds, TimeUnit.SECONDS, ArrayBlockingQueue(slots))
                    .apply { allowCoreThreadTimeOut(true) }
        }
    }

    private class Transfer(val request: Request, val timeout: Runnable, val uri: Uri) {
        val signal = CancellationSignal()
        var workFinished = false
        var cleanupFinished = false

        @Volatile
        var cancelled = false

        private val descriptor = AtomicReference<AssetFileDescriptor?>()

        fun checkActive() = check(!cancelled)

        fun attach(opened: AssetFileDescriptor): AssetFileDescriptor {
            descriptor.set(opened)
            checkActive()
            // Route the auto-close streams and cancellation through the same owner.
            val file = object : ParcelFileDescriptor(opened.parcelFileDescriptor) {
                override fun close() = closeDescriptor()
            }
            return AssetFileDescriptor(file, opened.startOffset, opened.declaredLength, opened.extras)
        }

        fun closeDescriptor() {
            descriptor.getAndSet(null)?.close()
        }

        fun cancelAccess() {
            try {
                // Closing an open descriptor must not wait for provider IPC.
                closeDescriptor()
            } finally {
                signal.cancel()
            }
        }
    }

    private companion object {
        const val saveCode = 0x4701
        const val openCode = 0x4702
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
    }
}
