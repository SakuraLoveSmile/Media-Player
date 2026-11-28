package cn.sakuralovesmile.mediaplayer

import java.io.ByteArrayInputStream
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLStreamHandler
import java.nio.ByteBuffer
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test

class WatchRangeReaderTest {
    private val length = 5_956_498_907L

    // Include the high bits so an offset truncated to 32 bits cannot pass.
    private fun byteAt(pos: Long): Byte = (pos xor (pos ushr 32)).toByte()

    private fun source(
        range: (Long, Long) -> String = { start, end -> "bytes $start-$end/$length" },
        truncateFirst: Boolean = false,
    ): Pair<WatchRangeReader, MutableList<Long>> {
        val requests = mutableListOf<Long>()
        val url = URL(null, "https://fixture.invalid/movie", object : URLStreamHandler() {
            override fun openConnection(u: URL) = object : HttpURLConnection(u) {
                private val bounds by lazy {
                    getRequestProperty("Range").removePrefix("bytes=").split('-').map { it.toLong() }
                }
                override fun connect() {}
                override fun disconnect() {}
                override fun usingProxy() = false
                override fun getResponseCode(): Int {
                    requests.add(bounds[0])
                    return HTTP_PARTIAL
                }
                override fun getHeaderField(name: String?): String? =
                    if (name.equals("Content-Range", true)) range(bounds[0], bounds[1]) else null

                override fun getInputStream(): ByteArrayInputStream {
                    val size = if (truncateFirst && requests.size == 1) 31
                               else (bounds[1] - bounds[0] + 1).toInt()
                    return ByteArrayInputStream(ByteArray(size) { byteAt(bounds[0] + it) })
                }
            }
        })
        return WatchRangeReader(url, mapOf(), "fixture", length) to requests
    }

    private fun verify(reader: WatchRangeReader, pos: Long, size: Int) {
        val out = ByteBuffer.allocateDirect(size)
        val n = minOf((length - pos), size.toLong()).toInt()
        while (out.position() < n) {
            val count = reader.readAt(pos + out.position(), out)
            check(count > 0) { "Premature end at $pos" }
        }
        val actual = ByteArray(n)
        out.flip()
        out.get(actual)
        assertArrayEquals(ByteArray(n) { byteAt(pos + it) }, actual)
    }

    @Test fun largeFileIndexBackwardSeekBlockBoundaryAndEof() {
        val (reader, requests) = source()
        reader.use {
            verify(it, length - 2048, 4096)
            verify(it, 4_294_967_297L, 131072)
            verify(it, 524288L - 8, 16)
            verify(it, 0, 131072)
            assertEquals(0, it.readAt(length, ByteBuffer.allocateDirect(1)))
            assertEquals(3, requests.size)
        }
    }

    @Test fun prematureResponseRetriesWithFreshBytes() {
        val (reader, requests) = source(truncateFirst = true)
        reader.use { verify(it, 162708783, 4096) }
        assertEquals(2, requests.size)
        assertEquals(requests[0], requests[1])
    }

    @Test fun wrongRangeFailsAndCancellationStopsFurtherRequests() {
        val (reader, requests) = source(range = { start, end -> "bytes ${start + 1}-$end/$length" })
        reader.use {
            assertEquals(-1, it.readAt(0, ByteBuffer.allocateDirect(32)))
            assertEquals(2, requests.size)
            it.cancel()
            assertEquals(-1, it.readAt(1024, ByteBuffer.allocateDirect(32)))
            assertEquals(2, requests.size)
        }
    }
}
