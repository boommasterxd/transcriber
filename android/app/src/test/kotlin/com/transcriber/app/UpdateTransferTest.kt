package com.transcriber.app

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.net.HttpURLConnection
import java.util.concurrent.TimeUnit

class UpdateTransferTest {
    @get:Rule
    val temp = TemporaryFolder()

    private val cache get() = UpdateCache(temp.root)
    private val target = UpdateTarget("1.2.3", payloadSize, 1, "Notes", digest)
    private val sum get() = "$digest  " + target.filename + "\n"

    @Test
    fun interruptedDownloadSurvivesReopeningAndRequestsOnlyMissingBytes() {
        val short = attempt("ab")
        assertThrows(TransferFailure::class.java, short::run)
        cache.prune()
        val saved = requireNotNull(cache.snapshot())
        assertEquals("paused", saved["phase"])
        assertEquals("Notes", saved["notes"])
        assertEquals(digest, saved["hash"])
        assertFalse(cache.apk(digest).exists())
        attempt("c", "bytes 2-2/3", expectedOffset = 2L).run()
        assertArrayEquals("abc".toByteArray(), cache.apk(digest).readBytes())
        assertFalse(cache.part(digest).exists())
        assertEquals("complete", cache.snapshot()?.get("phase"))
        val source = AssetSource { name, _, read ->
            assertEquals(target.checksums, name)
            read(response(sum))
        }
        UpdateTransfer(cache, source, target) {}.run()
        assertEquals(FULL_PROGRESS, cache.snapshot()?.get("percent"))
    }

    @Test
    fun ignoredRangeOverwritesThePartialRatherThanAppending() {
        cache.prepare(target)
        cache.part(digest).writeText("ab")
        attempt("abc", expectedOffset = 2L).run()
        assertEquals("abc", cache.apk(digest).readText())
    }

    @Test
    fun rejectsWrongBoundariesOverflowAndTamperingWithoutMakingAnApkAvailable() {
        cache.prepare(target)
        cache.part(digest).writeText("ab")
        val invalid = attempt("c", "bytes 1-1/3", expectedOffset = 2L)
        assertThrows(IllegalArgumentException::class.java, invalid::run)
        for (contents in listOf("abcX", "xyz")) {
            assertThrows(IllegalArgumentException::class.java, attempt(contents)::run)
            assertFalse(cache.apk(digest).exists())
            assertNull(cache.snapshot())
        }
    }

    @Test
    fun checksumBindsOnlyOneExactFileToGithubDigestBeforeRequestingApk() {
        val filename = target.filename
        assertEquals(digest, target.copy(digest = null).checksum(sum))
        val different = sum.replaceFirst('a', 'b')
        for (text in listOf("$digest  ../$filename\n", sum + sum, different, "a".repeat(tooLarge))) {
            val source = AssetSource { name, _, read ->
                assertEquals(target.checksums, name)
                read(response(text))
            }
            assertThrows(IllegalArgumentException::class.java) {
                UpdateTransfer(cache, source, target) {}.run()
            }
        }
        assertNull(cache.snapshot())
    }

    @Test
    fun cancelAndExpiryOnlyRemoveOwnedArtifacts() {
        cache.prepare(target)
        val external = temp.newFile("unrelated")
        val part = cache.part(digest)
        part.writeText("a")
        cache.prune(null)
        assertFalse(part.exists())
        assertNull(cache.snapshot())
        attempt("abc").run()
        val ready = cache.apk(digest)
        assertTrue(ready.setLastModified(System.currentTimeMillis() - TimeUnit.DAYS.toMillis(2)))
        assertNull(cache.snapshot())
        cache.prune()
        assertFalse(ready.exists())
        assertTrue(external.exists())
    }

    private fun attempt(text: String, range: String? = null, expectedOffset: Long = 0): UpdateTransfer {
        val source = AssetSource { name, offset, read ->
            if (name == target.checksums) {
                assertEquals(0L, offset)
                read(response(sum))
            } else {
                assertEquals(target.filename, name)
                assertEquals(expectedOffset, offset)
                read(response(text, range))
            }
        }
        return UpdateTransfer(cache, source, target) {}
    }

    private fun response(body: String, range: String? = null) = AssetResponse(
        if (range == null) HttpURLConnection.HTTP_OK else HttpURLConnection.HTTP_PARTIAL,
        -1,
        range,
        body.byteInputStream(),
    )

    private companion object {
        const val payloadSize = 3L
        const val tooLarge = 4097
        const val digest = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    }
}
