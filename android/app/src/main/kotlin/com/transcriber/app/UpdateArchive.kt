package com.transcriber.app

import android.content.Context
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.pm.PackageInfoCompat
import java.io.File
import java.io.OutputStream
import java.security.MessageDigest

internal data class UpdateArchive(val version: String, val digest: String, val bytes: Long) {
    init {
        validate(version, bytes, digest)
    }

    fun verify(context: Context): File {
        val file = File(context.cacheDir.canonicalFile, "updates/$digest.apk")
        require(file.canonicalFile == file && file.isFile)
        var valid = false
        try {
            require(file.length() == bytes)
            verifyStream(file)
            verifyPackage(context, file)
            valid = true
            return file
        } finally {
            if (!valid) file.delete()
        }
    }

    private fun verifyPackage(context: Context, file: File) {
        val manager = context.packageManager
        // The pill is declared but disabled on Full below Android 13.
        val archiveFlags = flags or PackageManager.GET_SERVICES or PackageManager.MATCH_DISABLED_COMPONENTS
        val archive = requireNotNull(manager.getPackageArchiveInfo(file.path, archiveFlags))
        val hasPill = archive.services.orEmpty().any { it.name == DictationPillService::class.java.name }
        require(hasPill != BuildConfig.STANDARD_EDITION)
        val current = manager.getPackageInfo(context.packageName, flags)
        require(official(current) && official(archive))
        require(archive.versionName == version && isUpgrade(current, archive))
    }

    // Hash the bytes again while staging. Only the exact verified file may be committed.
    fun verifyStream(file: File, output: OutputStream? = null) {
        val sha = MessageDigest.getInstance("SHA-256")
        var count = 0L
        file.inputStream().use { input ->
            val buffer = ByteArray(DEFAULT_BUFFER_SIZE)
            while (true) {
                val length = input.read(buffer)
                if (length == -1) break
                count += length
                require(count <= bytes)
                sha.update(buffer, 0, length)
                output?.write(buffer, 0, length)
            }
        }
        require(count == bytes && sha.digest().hex() == digest)
    }

    private fun isUpgrade(current: PackageInfo, archive: PackageInfo): Boolean {
        val newerBuild = PackageInfoCompat.getLongVersionCode(archive) > PackageInfoCompat.getLongVersionCode(current)
        val installed = current.versionName.orEmpty()
        val core = installed.substringBefore('-')
        if (!newerBuild || !stable.matches(core)) return false
        val target = version.split('.').map(String::toInt)
        val local = core.split('.').map(String::toInt)
        val first = target.indices.firstOrNull { target[it] != local[it] }
        return if (first != null) target[first] > local[first] else '-' in installed
    }

    companion object {
        private const val maxBytes = 150L * 1024 * 1024
        private val stable = Regex("""(0|[1-9]\d{0,8})(\.(0|[1-9]\d{0,8})){2}""")
        private val hash = Regex("[0-9a-f]{64}")

        fun validate(version: String, bytes: Long, digest: String?) {
            require(stable.matches(version) && bytes in 1..maxBytes)
            require(digest == null || hash.matches(digest))
        }

        // The release workflow checks this same offline signing identity.
        private const val signer = "b7577635cc8d1a994551ab4849dfaf155a0e02ab81caf731adbc51996bced005"

        @Suppress("DEPRECATION")
        private val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            PackageManager.GET_SIGNATURES
        }

        fun supported(context: Context): Boolean =
            official(context.packageManager.getPackageInfo(context.packageName, flags))

        @Suppress("DEPRECATION")
        private fun official(info: PackageInfo): Boolean {
            val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.signingInfo?.apkContentsSigners
            } else {
                info.signatures
            }
            val key = signatures?.singleOrNull() ?: return false
            return info.packageName == "com.transcriber.app" &&
                MessageDigest.getInstance("SHA-256").digest(key.toByteArray()).hex() == signer
        }

        private fun ByteArray.hex() = joinToString("") { "%02x".format(it) }
    }
}
