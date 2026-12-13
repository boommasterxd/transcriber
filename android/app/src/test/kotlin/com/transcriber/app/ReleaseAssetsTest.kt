package com.transcriber.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.net.HttpURLConnection
import java.net.URI
import javax.net.ssl.HttpsURLConnection

class ReleaseAssetsTest {
    @Test
    fun onlySendsTheRangeAndPublicClientHeadersToTheApprovedAssetHost() {
        val calls = mutableListOf<Connection>()
        val source = ReleaseAssets("1.2.3") {
            Connection(it, if (calls.isEmpty()) cdn else null).also(calls::add)
        }
        source.get("transcriber-1.2.3-android.apk", 2L) {
            assertEquals("c", it.input.reader().readText())
        }
        assertEquals(listOf("$release/transcriber-1.2.3-android.apk", cdn), calls.map { it.url.toString() })
        calls.forEach {
            assertTrue(it.closed)
            assertFalse(it.instanceFollowRedirects)
            assertNull(it.getRequestProperty("Authorization"))
            assertEquals("identity", it.getRequestProperty("Accept-Encoding"))
            assertEquals("bytes=2-", it.getRequestProperty("Range"))
        }
    }

    @Test
    fun disallowsUntrustedRedirectsAndUnboundedChains() {
        for (redirect in listOf("https://other.invalid", "http://github.com", "https://github.com:8080", "$cdn#x")) {
            val source = ReleaseAssets("1.2.3") {
                assertEquals("$release/SHA256SUMS", it.toString())
                Connection(it, redirect)
            }
            assertThrows(IllegalArgumentException::class.java) { source.get("SHA256SUMS", 0) {} }
        }
        val loop = ReleaseAssets("1.2.3") { Connection(it, cdn) }
        assertThrows(TransferFailure::class.java) { loop.get("SHA256SUMS", 0) {} }
    }

    private class Connection(address: URI, val redirect: String?) : HttpsURLConnection(address.toURL()) {
        var closed = false

        override fun getResponseCode() =
            if (redirect == null) HttpURLConnection.HTTP_PARTIAL else HttpURLConnection.HTTP_MOVED_TEMP

        override fun getHeaderField(name: String) = if (name == "Location") redirect else null
        override fun getInputStream() = "c".byteInputStream()
        override fun getContentLengthLong() = 1L
        override fun getCipherSuite() = "TLS"
        override fun getLocalCertificates() = null
        override fun getServerCertificates() = null
        override fun usingProxy() = false
        override fun connect() = Unit
        override fun disconnect() {
            closed = true
        }
    }

    private companion object {
        const val cdn = "https://release-assets.githubusercontent.com/file.apk"
        const val release = "https://github.com/boommasterxd/transcriber/releases/download/v1.2.3"
    }
}
