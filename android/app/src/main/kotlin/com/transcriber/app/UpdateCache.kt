package com.transcriber.app

import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.util.concurrent.TimeUnit

internal const val FULL_PROGRESS = 100
private const val MAX_NOTES = 8192
private const val DIGEST_LENGTH = 64

/** Only public release metadata crosses the channel. The download URL is never supplied by a caller. */
internal data class UpdateTarget(
    val version: String,
    val bytes: Long,
    val published: Long,
    val notes: String,
    val digest: String?,
) {
    init {
        UpdateArchive.validate(version, bytes, digest)
        require(published > 0 && notes.length <= MAX_NOTES)
    }

    val filename get() = if (BuildConfig.STANDARD_EDITION) {
        "transcriber-$version-standard-android.apk"
    } else {
        "transcriber-$version-android.apk"
    }
    val checksums get() = if (BuildConfig.STANDARD_EDITION) "SHA256SUMS-standard" else "SHA256SUMS"

    fun checksum(text: String): String {
        val hash = text.take(DIGEST_LENGTH)
        require(text == "$hash  $filename\n" && (digest == null || digest == hash))
        UpdateArchive.validate(version, bytes, hash)
        return hash
    }

    fun snapshot(phase: String, percent: Int): Map<String, Any?> = mapOf(
        "phase" to phase,
        "percent" to percent,
        "version" to version,
        "bytes" to bytes,
        "published" to published,
        "notes" to notes,
        "hash" to digest,
    )
}

/** A single resumable artifact, addressed by the checksum of the exact signed package. */
internal class UpdateCache(root: File) {
    private val directory = File(root.canonicalFile, "updates")
    private val record = File(directory, if (BuildConfig.STANDARD_EDITION) "release-standard" else "release")
    private val temporary = File(directory, "release.tmp")

    init {
        require(directory.canonicalFile == directory)
    }

    fun part(hash: String): File = owned(hash, "part")
    fun apk(hash: String): File = owned(hash, "apk")

    private fun owned(hash: String, extension: String): File {
        require(digest.matches(hash))
        val file = File(directory, "$hash.$extension")
        require(file.canonicalFile == file)
        return file
    }

    fun prepare(target: UpdateTarget) {
        val hash = requireNotNull(target.digest)
        if (!directory.isDirectory && !directory.mkdirs()) throw IOException("Update cache unavailable")
        prune(hash)
        require(temporary.canonicalFile == temporary && record.canonicalFile == record)
        DataOutputStream(temporary.outputStream()).use {
            it.writeUTF(target.version)
            it.writeLong(target.bytes)
            it.writeLong(target.published)
            it.writeUTF(target.notes)
            it.writeUTF(hash)
        }
        Files.move(temporary.toPath(), record.toPath(), StandardCopyOption.ATOMIC_MOVE)
    }

    fun snapshot(): Map<String, Any?>? {
        val target = read() ?: return null
        val hash = requireNotNull(target.digest)
        val ready = apk(hash)
        val partial = part(hash)
        val count = partial.length()
        return when {
            ready.isFile && ready.length() == target.bytes && fresh(ready) ->
                target.snapshot("complete", FULL_PROGRESS)
            partial.isFile && fresh(partial) && count in 1..target.bytes ->
                target.snapshot("paused", (count * FULL_PROGRESS / target.bytes).toInt())
            else -> null
        }
    }

    fun prune(keep: String? = read()?.digest) {
        directory.listFiles()?.forEach { file ->
            if (artifact.matches(file.name) && (file.nameWithoutExtension != keep || !fresh(file))) {
                file.delete()
            }
        }
        temporary.delete()
        if (keep == null) record.delete()
    }

    private fun read(): UpdateTarget? {
        if (!record.isFile || record.canonicalFile != record || record.length() !in 1..maxRecord) return null
        return runCatching {
            DataInputStream(record.inputStream()).use {
                UpdateTarget(it.readUTF(), it.readLong(), it.readLong(), it.readUTF(), it.readUTF())
            }
        }.getOrNull()
    }

    private fun fresh(file: File): Boolean = System.currentTimeMillis() - file.lastModified() in 0..day

    private companion object {
        const val maxRecord = 32_768L
        val day = TimeUnit.DAYS.toMillis(1)
        val digest = Regex("[0-9a-f]{64}")
        val artifact = Regex("""[0-9a-f]{64}\.(part|apk)""")
    }
}
