package com.transcriber.app

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import java.io.File
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit

@RunWith(AndroidJUnit4::class)
class AudioMetadataProbeTest {
    @get:Rule
    val temporary = TemporaryFolder(InstrumentationRegistry.getInstrumentation().targetContext.cacheDir)

    @Test
    fun readsDurationFromTheEngineOwnedCopy() {
        val cache = temporary.newFolder("cache")
        val shared = File(cache, "shared").apply { mkdir() }
        val file = File(shared, "1_00000000-0000-0000-0000-000000000001_sample.wav")
        val quota = AudioCacheQuota()
        val owner = quota.owner(cache)
        val otherEngine = quota.owner(cache)
        val pcm = ByteArray(BoundedWaveWriter.sampleRate * BoundedWaveWriter.bytesPerSample)
        val bytes = (BoundedWaveWriter.headerBytes + pcm.size).toLong()
        val lease = owner.reserve(file, bytes)
        val writer = BoundedWaveWriter(file, bytes)
        try {
            writer.append(pcm)
            writer.finish()
            lease.finishWriting()

            assertNull(duration(otherEngine, file))
            assertEquals(1_000L, duration(owner, file))
            assertTrue(owner.discard(file.path))
        } finally {
            writer.close()
            owner.close()
            otherEngine.close()
        }
    }

    private fun duration(owner: AudioCacheQuota.Owner, file: File): Long? {
        val result = CompletableFuture<Long?>()
        AudioMetadataProbe.readDuration(owner, file.path) { result.complete(it) }
        return result.get(5, TimeUnit.SECONDS)
    }
}
