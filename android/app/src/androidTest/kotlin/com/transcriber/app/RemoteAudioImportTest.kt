package com.transcriber.app

import android.content.ContextWrapper
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.os.Process
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/** Real Binder death and URI grants are essential to this recovery boundary. */
@RunWith(AndroidJUnit4::class)
class RemoteAudioImportTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private val fixture = Uri.parse("content://${instrumentation.context.packageName}.blocking")

    @get:Rule
    val temporary = TemporaryFolder(context.cacheDir)

    private val cacheContext by lazy {
        val root = temporary.newFolder("cache")
        object : ContextWrapper(context) { override fun getCacheDir(): File = root }
    }

    @Test
    fun uncooperativeProviderCannotKeepTheImportSlotAfterDeadlineOrCancellation() {
        for (phase in listOf("metadata", "type", "open", "read")) {
            val before = files()
            command("reset")
            val blocked = Import("$phase.wav")
            try {
                blocked.start()
                command("entered")
                if (phase == "metadata") {
                    blocked.awaitReply(deadlineTimeoutSeconds)
                } else {
                    instrumentation.runOnMainSync { blocked.coordinator.cancel() }
                    blocked.awaitReply()
                }
                await(blocked.finished)
                assertNull(blocked.path)
                assertEquals(before, files())
                verifySuccessfulImport()
            } finally {
                blocked.close()
                command("release")
            }
        }
    }

    @Test
    fun providerFailureAfterPartialAudioNeverHandsOffATruncatedFile() {
        val before = files()
        val failed = Import("error.wav")
        try {
            failed.start()
            failed.awaitReply()
            assertNull(failed.path)
            assertEquals(before, files())
            verifySuccessfulImport("known.wav", AudioCacheQuota(maximumBytes = 4))
        } finally {
            failed.close()
        }
    }

    private fun verifySuccessfulImport(name: String = "valid.wav", quota: AudioCacheQuota = AudioCacheQuota.shared) {
        val valid = Import(name, quota)
        try {
            valid.start()
            valid.awaitReply()
            val file = File(checkNotNull(valid.path))
            assertTrue(valid.owner.owns(file.path))
            assertEquals(listOf<Byte>(1, 2, 3, 4), file.readBytes().toList())
            assertTrue(valid.owner.discard(file.path))
        } finally {
            valid.close()
        }
    }

    private fun command(method: String) {
        context.contentResolver.call(fixture, method, null, null)
    }

    private fun files(): Set<String> = File(cacheContext.cacheDir, "shared").list().orEmpty().toSet()

    private fun await(latch: CountDownLatch, timeoutSeconds: Long = testTimeoutSeconds) {
        assertTrue("Remote audio import timed out", latch.await(timeoutSeconds, TimeUnit.SECONDS))
    }

    private inner class Import(name: String, quota: AudioCacheQuota = AudioCacheQuota.shared) {
        val owner = quota.owner(cacheContext.cacheDir)
        val finished = CountDownLatch(1)
        private val reply = CountDownLatch(1)
        private val uri = Uri.withAppendedPath(fixture, name)
        private val control = BoundedAudioImports.createControl()
        val coordinator = BoundedAudioImports.createCoordinator(control)
        private var started = false
        var path: String? = null

        fun start() {
            val extras = Bundle().apply { putString("uri", uri.toString()) }
            context.contentResolver.call(fixture, "grant", context.packageName, extras)
            assertEquals(
                "Fixture read grant",
                PackageManager.PERMISSION_GRANTED,
                context.checkUriPermission(
                    uri,
                    Process.myPid(),
                    Process.myUid(),
                    Intent.FLAG_GRANT_READ_URI_PERMISSION,
                ),
            )
            assertNotNull(
                "Fixture provider visibility",
                context.packageManager.resolveContentProvider(uri.authority!!, 0),
            )
            assertTrue(BoundedAudioImports.canRead(context, uri))
            instrumentation.runOnMainSync {
                started = true
                coordinator.start {
                    try {
                        BoundedAudioImports.copy(cacheContext, uri, "audio/wav", owner, control)
                    } finally {
                        finished.countDown()
                    }
                }
                coordinator.takePath {
                    path = it
                    reply.countDown()
                }
            }
        }

        fun awaitReply(timeoutSeconds: Long = testTimeoutSeconds) = await(reply, timeoutSeconds)

        fun close() {
            instrumentation.runOnMainSync { coordinator.cancel() }
            if (started) await(finished)
            owner.cleanup(enforceQuota = false)
            owner.close()
        }
    }

    private companion object {
        const val testTimeoutSeconds = 15L
        const val deadlineTimeoutSeconds = 75L
    }
}
