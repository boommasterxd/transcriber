package com.transcriber.app

import android.app.Service
import android.content.Intent
import android.net.Uri
import android.os.Binder
import android.os.CancellationSignal
import android.os.IBinder
import android.os.Parcel
import android.os.ParcelFileDescriptor
import android.os.Process
import java.io.IOException
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/** Only this disposable process calls foreign providers, including stream close. */
class AudioImportService : Service() {
    private val opened = AtomicBoolean()
    private val worker = ThreadPoolExecutor(1, 1, 0L, TimeUnit.MILLISECONDS, ArrayBlockingQueue(1))
    private val source by lazy { ResolverAudioImportSource(contentResolver) }
    private val endpoint = object : Binder() {
        override fun onTransact(code: Int, data: Parcel, reply: Parcel?, flags: Int): Boolean {
            if (code == IBinder.INTERFACE_TRANSACTION) {
                reply?.writeString(AudioImportProtocol.descriptor)
                return true
            }
            check(Binder.getCallingUid() == Process.myUid())
            data.enforceInterface(AudioImportProtocol.descriptor)
            val uri = Uri.parse(requireNotNull(data.readString()))
            val callback = requireNotNull(data.readStrongBinder())
            try {
                worker.execute { respond(code, uri, callback) }
            } catch (_: java.util.concurrent.RejectedExecutionException) {
                reject(callback)
            }
            return true
        }
    }

    private fun respond(code: Int, uri: Uri, callback: IBinder) {
        val response = Parcel.obtain()
        try {
            require(uri.scheme == "content" && BoundedAudioImports.canRead(this, uri))
            response.writeInterfaceToken(AudioImportProtocol.descriptor)
            response.writeInt(0)
            when (code) {
                AudioImportProtocol.metadata -> writeMetadata(uri, response)
                AudioImportProtocol.mimeType -> response.writeString(source.mimeType(uri)?.take(maximumMetadataChars))
                AudioImportProtocol.open -> {
                    writePipe(uri, callback)
                    return
                }
                else -> throw IllegalArgumentException("Unknown audio import operation")
            }
            callback.transact(AudioImportProtocol.response, response, null, IBinder.FLAG_ONEWAY)
        } catch (_: Exception) {
            reject(callback)
        } finally {
            response.recycle()
        }
    }

    private fun reject(callback: IBinder) {
        val response = Parcel.obtain()
        try {
            response.writeInterfaceToken(AudioImportProtocol.descriptor)
            response.writeInt(1)
            runCatching { callback.transact(AudioImportProtocol.response, response, null, IBinder.FLAG_ONEWAY) }
        } finally {
            response.recycle()
        }
    }

    override fun onBind(intent: Intent?): IBinder = endpoint

    override fun onUnbind(intent: Intent?): Boolean {
        // The main looper never runs provider code, so unbind can always reclaim it.
        Process.killProcess(Process.myPid())
        return false
    }

    private fun writeMetadata(uri: Uri, reply: Parcel) {
        val metadata = source.metadata(uri, CancellationSignal())
        reply.writeString(metadata.name?.take(maximumMetadataChars))
        reply.writeLong(metadata.size ?: -1L)
    }

    private fun writePipe(uri: Uri, callback: IBinder) {
        check(opened.compareAndSet(false, true))
        val input = source.open(uri, CancellationSignal()) ?: throw IOException("No audio")
        var output: ParcelFileDescriptor? = null
        var delivered = false
        try {
            input.use {
                val length = it.length
                if (length == 0L || length > maximumAudioBytes) throw IOException("Invalid audio size")
                val pipe = ParcelFileDescriptor.createReliablePipe()
                output = pipe[1]
                pipe[0].use { readEnd ->
                    sendPipe(readEnd, length, callback)
                }
                delivered = true
                it.createInputStream().use { stream ->
                    copyAudio(stream, ParcelFileDescriptor.AutoCloseOutputStream(output))
                }
            }
            output?.close()
        } catch (failure: IOException) {
            failPipe(output, delivered, failure)
        } catch (failure: android.os.RemoteException) {
            failPipe(output, delivered, failure)
        } catch (_: RuntimeException) {
            failPipe(output, delivered, IOException("Audio import failed"))
        }
    }

    private fun sendPipe(readEnd: ParcelFileDescriptor, length: Long, callback: IBinder) {
        val reply = Parcel.obtain()
        try {
            reply.writeInterfaceToken(AudioImportProtocol.descriptor)
            reply.writeInt(0)
            reply.writeLong(length)
            // Transfer silently: normal close signals a broken pipe.
            readEnd.writeToParcel(reply, android.os.Parcelable.PARCELABLE_WRITE_RETURN_VALUE)
            check(callback.transact(AudioImportProtocol.response, reply, null, IBinder.FLAG_ONEWAY))
        } finally {
            // Release the duplicated reader before streaming so early EOF works.
            reply.recycle()
        }
    }

    private fun failPipe(output: ParcelFileDescriptor?, delivered: Boolean, failure: Exception) {
        if (!delivered) {
            runCatching { output?.close() }
            throw failure
        }
        runCatching { output?.closeWithError("Audio import failed") }
    }

    private fun copyAudio(input: java.io.InputStream, output: java.io.OutputStream) {
        val buffer = ByteArray(copyBlockBytes)
        var total = 0L
        while (true) {
            val count = input.read(buffer, 0, minOf(buffer.size.toLong(), maximumAudioBytes - total + 1).toInt())
            if (count < 0) return
            if (count == 0) throw IOException("Empty audio read")
            total += count
            if (total > maximumAudioBytes) throw IOException("Audio size exceeded")
            output.write(buffer, 0, count)
        }
    }

    private companion object {
        const val maximumAudioBytes = 100L * 1024 * 1024
        const val copyBlockBytes = 128 * 1024
        const val maximumMetadataChars = 1024
    }
}
