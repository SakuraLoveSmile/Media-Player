package cn.sakuralovesmile.mediaplayer

import androidx.annotation.Keep
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.Closeable
import java.io.DataInputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.nio.ByteBuffer
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicInteger

internal class WatchMediaStreams(messenger: BinaryMessenger) : Closeable {
    private val channel = MethodChannel(messenger, "media_player/watch_stream")
    private val owned = mutableSetOf<Long>()

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "open" -> {
                    val id = WatchStreamSources.register(
                        requireNotNull(call.argument<Number>("handle")).toLong(),
                        WatchSource(
                            URL(requireNotNull(call.argument<String>("url"))),
                            requireNotNull(call.argument<Map<String, String>>("headers")),
                            requireNotNull(call.argument<String>("agent")),
                            requireNotNull(call.argument<Number>("length")).toLong(),
                        ),
                    )
                    if (id != null) owned.add(id)
                    result.success(id)
                }
                "close" -> {
                    val id = (call.arguments as Number).toLong()
                    if (owned.remove(id)) WatchStreamSources.release(id)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun close() {
        channel.setMethodCallHandler(null)
        owned.forEach(WatchStreamSources::release)
        owned.clear()
    }
}

internal data class WatchSource(
    val url: URL,
    val headers: Map<String, String>,
    val agent: String,
    val length: Long,
)

@Keep
internal object WatchStreamSources {
    private val sources = ConcurrentHashMap<Long, WatchSource>()
    private val nextId = AtomicInteger()
    private val loaded by lazy {
        try {
            System.loadLibrary("watch_input")
            true
        } catch (_: UnsatisfiedLinkError) {
            false
        }
    }
    private external fun registerProtocol(handle: Long, key: Long): Boolean

    fun register(handle: Long, source: WatchSource): Long? {
        if (!loaded) return null
        val id = nextId.incrementAndGet().toLong()
        if (!registerProtocol(handle, id)) return null
        sources[id] = source
        return id
    }

    @JvmStatic fun openReader(id: Long): WatchRangeReader? =
        sources[id]?.let { WatchRangeReader(it.url, it.headers, it.agent, it.length) }

    fun release(id: Long) { sources.remove(id) }
}

/** Each demuxer open owns its cursor and HTTP connection. */
@Keep
internal class WatchRangeReader(
    private val url: URL,
    private val headers: Map<String, String>,
    private val agent: String,
    val length: Long,
) : Closeable {
    @Volatile private var cancelled = false
    private val blockSize = 512 * 1024
    private val cache = object : LinkedHashMap<Long, ByteArray>(4, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Long, ByteArray>?) = size > 3
    }
    private var connection: HttpURLConnection? = null
    private var input: DataInputStream? = null
    private var cursor = -1L
    private var responseEnd = -1L

    // Invoked on mpv's reader thread; target is valid only for this call.
    fun readAt(offset: Long, target: ByteBuffer): Int {
        if (cancelled || offset !in 0..length) return -1
        if (offset == length || !target.hasRemaining()) return 0
        val start = offset - offset % blockSize
        return try {
            val block = cache[start] ?: loadBlock(start).also { cache[start] = it }
            val within = (offset - start).toInt()
            val n = minOf(target.remaining(), block.size - within)
            target.put(block, within, n)
            n
        } catch (_: IOException) {
            -1
        }
    }

    fun cancel() { cancelled = true }

    override fun close() {
        disconnect()
        cache.clear()
    }

    private fun loadBlock(start: Long): ByteArray {
        val bytes = ByteArray(minOf(blockSize.toLong(), length - start).toInt())
        for (attempt in 0..1) {
            if (cancelled) throw IOException("Read cancelled")
            try {
                var read = 0
                while (read < bytes.size) {
                    val pos = start + read
                    if (pos != cursor || pos > responseEnd) connectAt(pos)
                    val count = minOf((bytes.size - read).toLong(), responseEnd - pos + 1).toInt()
                    val received = requireNotNull(input).read(bytes, read, count)
                    if (received <= 0 || cancelled) throw IOException("Incomplete media range")
                    cursor += received
                    read += received
                }
                return bytes
            } catch (e: IOException) {
                disconnect()
                if (attempt == 1) throw e
            }
        }
        throw IOException("Range read failed")
    }

    private fun connectAt(start: Long) {
        disconnect()
        val http = url.openConnection() as HttpURLConnection
        connection = http
        http.instanceFollowRedirects = false
        http.useCaches = false
        http.connectTimeout = 5000
        http.readTimeout = 8000
        headers.forEach { (k, v) -> http.setRequestProperty(k, v) }
        http.setRequestProperty("User-Agent", agent)
        http.setRequestProperty("Accept-Encoding", "identity")
        // Bound each transfer: closing a multi-gigabyte response on a seek
        // can leave some Android HTTP stacks draining the abandoned body.
        val last = start + minOf(length - start, 2L * 1024 * 1024) - 1
        http.setRequestProperty("Range", "bytes=$start-$last")
        if (http.responseCode != HttpURLConnection.HTTP_PARTIAL) throw IOException("Range unavailable")
        val value = http.getHeaderField("Content-Range").orEmpty()
        val match = RANGE.matchEntire(value) ?: throw IOException("Invalid media range")
        val end = match.groupValues[2].toLongOrNull() ?: throw IOException("Invalid range end")
        if (match.groupValues[1].toLongOrNull() != start || end !in start..last ||
            match.groupValues[3].toLongOrNull() != length ||
            !http.contentEncoding.orEmpty().let { it.isEmpty() || it.equals("identity", true) }) {
            throw IOException("Unexpected media range")
        }
        responseEnd = end
        input = DataInputStream(http.inputStream)
        cursor = start
    }

    private fun disconnect() {
        connection?.disconnect()
        connection = null
        try { input?.close() } catch (_: IOException) {}
        input = null
        cursor = -1
    }

    companion object {
        private val RANGE = Regex("""bytes (\d+)-(\d+)/(\d+)""", RegexOption.IGNORE_CASE)
    }
}
