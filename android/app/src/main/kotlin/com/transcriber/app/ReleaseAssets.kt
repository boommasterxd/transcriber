package com.transcriber.app

import java.io.IOException
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URI
import javax.net.ssl.HttpsURLConnection

internal class TransferFailure(val code: String) : IOException()

internal data class AssetResponse(
    val status: Int,
    val length: Long,
    val range: String?,
    val input: InputStream,
)

internal fun interface AssetSource {
    fun get(name: String, offset: Long, consume: (AssetResponse) -> Unit)
}

/** The release index never supplies a URL, HTTP header, or credentials for downloads. */
internal class ReleaseAssets(
    private val version: String,
    private val connect: (URI) -> HttpsURLConnection = { it.toURL().openConnection() as HttpsURLConnection },
) : AssetSource {
    @Volatile
    private var connection: HttpsURLConnection? = null

    @Volatile
    private var interrupted = false

    fun interrupt() {
        interrupted = true
        connection?.disconnect()
    }

    override fun get(name: String, offset: Long, consume: (AssetResponse) -> Unit) {
        var url = URI("https://github.com/boommasterxd/transcriber/releases/download/v$version/$name")
        repeat(maxRequests) {
            require(allowed(url))
            val http = connect(url)
            connection = http
            try {
                if (interrupted) throw TransferFailure("cancelled")
                configure(http, offset)
                val code = http.responseCode
                when (code) {
                    HttpURLConnection.HTTP_OK, HttpURLConnection.HTTP_PARTIAL -> {
                        read(http, code, consume)
                        return
                    }
                    HttpURLConnection.HTTP_FORBIDDEN, tooManyRequests -> throw TransferFailure("rateLimit")
                    in redirects -> url = url.resolve(requireNotNull(http.getHeaderField("Location")))
                    else -> throw TransferFailure("network")
                }
            } finally {
                connection = null
                http.disconnect()
            }
        }
        throw TransferFailure("invalid")
    }

    private fun configure(http: HttpsURLConnection, offset: Long) {
        http.instanceFollowRedirects = false
        http.useCaches = false
        http.connectTimeout = connectTimeoutMs
        http.readTimeout = readTimeoutMs
        http.setRequestProperty("User-Agent", "Transcriber-Android")
        http.setRequestProperty("Accept-Encoding", "identity")
        if (offset > 0) http.setRequestProperty("Range", "bytes=$offset-")
    }

    private fun read(http: HttpsURLConnection, code: Int, consume: (AssetResponse) -> Unit) {
        require(http.contentEncoding == null || http.contentEncoding.equals("identity", ignoreCase = true))
        val range = http.getHeaderField("Content-Range")
        http.inputStream.use { consume(AssetResponse(code, http.contentLengthLong, range, it)) }
    }

    companion object {
        private const val maxRequests = 4
        private const val httpsPort = 443
        private const val tooManyRequests = 429
        private const val connectTimeoutMs = 15_000
        private const val readTimeoutMs = 20_000
        private val redirects = setOf(301, 302, 303, 307, 308)
        private val hosts = setOf("github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com")

        fun allowed(uri: URI): Boolean = uri.scheme == "https" && uri.host in hosts &&
            (uri.port == -1 || uri.port == httpsPort) && uri.userInfo == null && uri.fragment == null
    }
}
