package com.transcriber.app

import android.os.Binder
import android.os.Parcel
import android.os.Process
import java.io.Closeable
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** An asynchronous reply can be failed locally even if provider Binder I/O hangs. */
internal class AudioImportReply<T>(private val read: (Parcel) -> T) : Binder() {
    private val ready = CountDownLatch(1)
    private var outcome: Result<T>? = null
    private var consumed = false

    override fun onTransact(code: Int, data: Parcel, reply: Parcel?, flags: Int): Boolean {
        if (code != AudioImportProtocol.response) return false
        check(Binder.getCallingUid() == Process.myUid())
        data.enforceInterface(AudioImportProtocol.descriptor)
        complete(
            runCatching {
                if (data.readInt() != 0) throw IOException("Audio provider failed")
                read(data)
            },
        )
        return true
    }

    fun fail() = complete(Result.failure(IOException("Audio importer disconnected")))

    @Synchronized
    fun discard() {
        consumed = true
        (outcome?.getOrNull() as? Closeable)?.close()
        outcome = null
    }

    @Synchronized
    private fun complete(value: Result<T>) {
        if (consumed || outcome != null) {
            (value.getOrNull() as? Closeable)?.close()
        } else {
            outcome = value
            ready.countDown()
        }
    }

    fun await(): T {
        if (!ready.await(replyTimeoutSeconds, TimeUnit.SECONDS)) fail()
        return synchronized(this) {
            consumed = true
            val result = checkNotNull(outcome)
            outcome = null
            result.getOrThrow()
        }
    }

    private companion object {
        const val replyTimeoutSeconds = 60L
    }
}
