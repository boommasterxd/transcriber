package com.transcriber.app

import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.concurrent.TimeUnit

/** A single attempt. Only an explicit retry can request the remaining bytes. */
internal class UpdateTransfer(
    private val cache: UpdateCache,
    private val source: AssetSource,
    private val target: UpdateTarget,
    private val progress: (Int) -> Unit,
) {
    private val started = System.nanoTime()

    @Volatile
    var interrupted = false

    fun run() {
        val hash = checksum()
        checkActive()
        storage { cache.prepare(target.copy(digest = hash)) }
        val apk = cache.apk(hash)
        val part = cache.part(hash)
        val archive = UpdateArchive(target.version, hash, target.bytes)
        if (apk.isFile && apk.length() == target.bytes) {
            validate(apk, archive)
            return
        }
        if (part.length() > target.bytes) part.delete()
        try {
            if (part.length() < target.bytes) download(part)
            validate(part, archive)
            checkActive()
            storage { Files.move(part.toPath(), apk.toPath(), StandardCopyOption.ATOMIC_MOVE) }
        } catch (error: IllegalArgumentException) {
            part.delete()
            throw error
        }
    }

    private fun checksum(): String {
        val bytes = ByteArrayOutputStream()
        source.get(target.checksums, 0) { response ->
            require(response.status == HttpURLConnection.HTTP_OK && response.range == null)
            require(response.length <= maxChecksum)
            val chunk = ByteArray(maxChecksum)
            while (true) {
                checkActive()
                val count = response.input.read(chunk)
                if (count < 0) break
                require(bytes.size() + count <= maxChecksum)
                bytes.write(chunk, 0, count)
            }
        }
        return target.checksum(bytes.toString("US-ASCII"))
    }

    private fun download(part: File) {
        val offset = part.length()
        val end = target.bytes - 1
        val total = target.bytes
        source.get(target.filename, offset) { response ->
            val start = when (response.status) {
                HttpURLConnection.HTTP_OK -> {
                    require(response.range == null)
                    0L
                }
                HttpURLConnection.HTTP_PARTIAL -> {
                    require(offset > 0 && response.range == "bytes $offset-$end/$total")
                    offset
                }
                else -> throw IllegalArgumentException("Invalid range response")
            }
            require(response.length == -1L || response.length == total - start)
            storage { FileOutputStream(part, start > 0) }.use { output ->
                stream(response, output, start)
                storage { output.fd.sync() }
            }
        }
    }

    private fun stream(response: AssetResponse, output: FileOutputStream, start: Long) {
        var count = start
        val chunk = ByteArray(bufferSize)
        while (true) {
            checkActive()
            val length = response.input.read(chunk)
            if (length < 0) break
            count += length
            require(count <= target.bytes)
            storage { output.write(chunk, 0, length) }
            progress((count * FULL_PROGRESS / target.bytes).toInt())
        }
        if (count != target.bytes) throw TransferFailure("network")
    }

    private fun validate(file: File, archive: UpdateArchive) {
        checkActive()
        try {
            storage { archive.verifyStream(file) }
        } catch (error: IllegalArgumentException) {
            file.delete()
            throw error
        }
    }

    private fun checkActive() {
        if (interrupted) throw TransferFailure("cancelled")
        if (System.nanoTime() - started > timeout) throw TransferFailure("network")
    }

    private inline fun <T> storage(block: () -> T): T = try {
        block()
    } catch (_: IOException) {
        throw TransferFailure("storage")
    }

    private companion object {
        const val maxChecksum = 4096
        const val bufferSize = 64 * 1024
        val timeout = TimeUnit.MINUTES.toNanos(5)
    }
}
