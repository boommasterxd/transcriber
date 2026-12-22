package com.transcriber.app

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.res.AssetFileDescriptor
import android.net.Uri
import android.os.CancellationSignal
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Parcel
import android.os.ParcelFileDescriptor
import java.io.Closeable
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Worker-side proxy. Cancellation unbinds and kills provider I/O in the service. */
internal class RemoteAudioImportSource(private val context: Context) : AudioImportSource, Closeable {
    private val main = Handler(Looper.getMainLooper())
    private val ready = CountDownLatch(1)
    private val died = CountDownLatch(1)
    private var binder: IBinder? = null
    private var activeReply: AudioImportReply<*>? = null
    private var closed = false
    private var dead = false
    private var bound = false
    private val connection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName, service: IBinder) {
            synchronized(this@RemoteAudioImportSource) { binder = service }
            try {
                service.linkToDeath({ disconnected() }, 0)
            } catch (_: android.os.RemoteException) {
                disconnected()
            }
            ready.countDown()
            if (isClosed()) releaseBinding()
        }

        override fun onServiceDisconnected(name: ComponentName) {
            disconnected()
            releaseBinding()
        }

        override fun onNullBinding(name: ComponentName) { onServiceDisconnected(name) }
        override fun onBindingDied(name: ComponentName) { onServiceDisconnected(name) }
    }

    fun connect() {
        main.post {
            if (!isClosed()) {
                val intent = Intent(context, AudioImportService::class.java)
                bound = try {
                    context.bindService(intent, connection, Context.BIND_AUTO_CREATE)
                } catch (_: SecurityException) {
                    false
                }
                if (!bound) disconnected()
            } else {
                died.countDown()
            }
        }
        val connected = ready.await(connectionTimeoutSeconds, TimeUnit.SECONDS)
        val unavailable = synchronized(this) { closed || dead || binder == null }
        if (!connected || unavailable) {
            throw IOException("Audio importer unavailable")
        }
    }

    override fun metadata(uri: Uri, signal: CancellationSignal): AudioImportMetadata =
        request(AudioImportProtocol.metadata, uri) {
            AudioImportMetadata(it.readString(), it.readLong().takeIf { size -> size >= 0 })
        }

    override fun mimeType(uri: Uri): String? = request(AudioImportProtocol.mimeType, uri) { it.readString() }

    override fun open(uri: Uri, signal: CancellationSignal): AudioImportHandle =
        request(AudioImportProtocol.open, uri) {
            val length = it.readLong()
            AudioImportHandle(
                AssetFileDescriptor(
                    ParcelFileDescriptor.CREATOR.createFromParcel(it),
                    0,
                    AssetFileDescriptor.UNKNOWN_LENGTH,
                ),
                length,
            )
        }

    override fun close() {
        synchronized(this) {
            closed = true
            activeReply?.fail()
        }
        ready.countDown()
        main.post {
            // If binding is in flight, its callback installs death tracking first.
            if (synchronized(this) { binder != null }) {
                releaseBinding()
            } else if (!bound) {
                died.countDown()
            }
        }
    }

    fun awaitShutdown() {
        // Allow the service death notification to arrive before reusing this slot.
        if (!died.await(shutdownTimeoutSeconds, TimeUnit.SECONDS)) {
            main.post { releaseBinding() }
        }
    }

    private fun <T> request(code: Int, uri: Uri, read: (Parcel) -> T): T {
        val data = Parcel.obtain()
        val response = AudioImportReply(read)
        try {
            data.writeInterfaceToken(AudioImportProtocol.descriptor)
            data.writeString(uri.toString())
            data.writeStrongBinder(response)
            synchronized(this) {
                if (closed || dead) throw IOException("Audio importer disconnected")
                activeReply = response
                if (binder?.transact(code, data, null, IBinder.FLAG_ONEWAY) != true) response.fail()
            }
            return response.await()
        } catch (_: android.os.RemoteException) {
            throw IOException("Audio importer disconnected")
        } finally {
            data.recycle()
            synchronized(this) { activeReply = null }
            response.discard()
        }
    }

    private fun disconnected() {
        synchronized(this) {
            dead = true
            activeReply?.fail()
        }
        ready.countDown()
        died.countDown()
    }

    private fun isClosed() = synchronized(this) { closed }

    private fun releaseBinding() {
        if (bound) {
            context.unbindService(connection)
            bound = false
        }
    }

    private companion object {
        const val connectionTimeoutSeconds = 60L
        const val shutdownTimeoutSeconds = 5L
    }
}
