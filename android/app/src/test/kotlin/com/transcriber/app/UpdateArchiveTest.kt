package com.transcriber.app

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertThrows
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayOutputStream

class UpdateArchiveTest {
    @get:Rule
    val temp = TemporaryFolder()

    @Test
    fun stagingRejectsReplacedOrTruncatedBytes() {
        val file = temp.newFile()
        val expected = "abc".toByteArray()
        val archive = UpdateArchive("1.2.3", digest, expected.size.toLong())
        file.writeBytes(expected)
        val output = ByteArrayOutputStream()
        archive.verifyStream(file, output)
        assertArrayEquals(expected, output.toByteArray())
        for (replacement in listOf("abd", "ab", "abcd")) {
            file.writeText(replacement)
            assertThrows(IllegalArgumentException::class.java) {
                archive.verifyStream(file, ByteArrayOutputStream())
            }
        }
    }

    @Test
    fun channelInputCannotChooseArbitraryPathsOrPreviewVersions() {
        for (version in listOf("../other", "1.2.3-beta", "01.2.3")) {
            assertThrows(IllegalArgumentException::class.java) { UpdateArchive(version, digest, 1) }
        }
        assertThrows(IllegalArgumentException::class.java) { UpdateArchive("1.2.3", "../file", 1) }
        assertThrows(IllegalArgumentException::class.java) { UpdateArchive("1.2.3", digest, Long.MAX_VALUE) }
    }

    private companion object {
        const val digest = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    }
}
