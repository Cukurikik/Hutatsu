package com.hutatsu.app

import android.content.Context
import android.os.Handler
import android.os.Looper
import fi.iki.elonen.NanoHTTPD
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.libtorrent4j.Priority
import org.libtorrent4j.SessionManager
import org.libtorrent4j.TorrentFlags
import org.libtorrent4j.TorrentHandle
import org.libtorrent4j.TorrentInfo
import java.io.File
import java.io.InputStream
import java.io.RandomAccessFile

/**
 * Native torrent streaming engine (Phase 1).
 *
 * Streams a magnet/.torrent by downloading pieces in playback order and
 * serving the largest video file over a local HTTP server that mpv opens.
 * One active stream at a time (Phase 1). Everything is inert until Dart calls
 * `startStream`; the session is created lazily and torn down on `stopStream`.
 *
 * Channel protocol (com.hutatsu.app/torrent):
 *   startStream {uri}       -> {id, localUrl}   (returns once head-buffered)
 *   stopStream  {id}        -> null
 * Events (com.hutatsu.app/torrent/events):
 *   {id, state, bufferPct, peers, downSpeedBps, error?}
 *   state in finding|buffering|ready|error
 */
class TorrentEngine(
    private val context: Context,
    messenger: BinaryMessenger,
) {
    private val method = MethodChannel(messenger, "com.hutatsu.app/torrent")
    private val events = EventChannel(messenger, "com.hutatsu.app/torrent/events")
    private val main = Handler(Looper.getMainLooper())

    private var eventSink: EventChannel.EventSink? = null

    // Single active session/stream (Phase 1).
    private var session: SessionManager? = null
    private var handle: TorrentHandle? = null
    private var server: StreamServer? = null
    private var activeId: String? = null
    private var poller: Thread? = null
    @Volatile private var stopped = false

    // Monotonic session generation (ronde 58 lifecycle audit).
    // Every start and every stop bumps it SYNCHRONOUSLY in the
    // method-call handler, in call order, before any thread is
    // spawned (ronde 58 re-review HIGH 2): a stop acknowledged
    // before a start thread is even scheduled makes that
    // thread's generation stale, so it aborts before creating
    // a session or contacting peers instead of seeding as an
    // orphan Dart no longer tracks. A start thread that was
    // still resolving metadata when stop (or a newer start)
    // landed likewise aborts before downloading.
    @Volatile private var generation = 0
    // Generation that created the current session; a delayed
    // stop thread only tears down a session at or before its
    // own generation, never a newer start's session.
    private var sessionGeneration = 0
    private val sessionLock = Any()

    init {
        method.setMethodCallHandler { call, result ->
            when (call.method) {
                "ping" -> result.success("ok")
                "startStream" -> {
                    val uri = call.argument<String>("uri")
                    val allowMobileData = call.argument<Boolean>("allowMobileData") ?: false
                    val fileIndex = (call.argument<Number>("fileIndex"))?.toInt()
                    val episode = (call.argument<Number>("episode"))?.toInt()
                    if (uri.isNullOrBlank()) {
                        result.error("bad_args", "uri required", null)
                    } else if (isMetered() && !allowMobileData) {
                        // Wi-Fi gate before any generation is
                        // assigned: a refused start must not
                        // orphan the stream already running.
                        result.error(
                            "wifi_only",
                            "Torrents are set to Wi-Fi only",
                            null,
                        )
                    } else {
                        // Generation assigned here, in handler
                        // order, before the worker thread exists.
                        val gen = synchronized(sessionLock) {
                            stopped = false
                            ++generation
                        }
                        startStream(gen, uri, fileIndex, episode, result)
                    }
                }
                "stopStream" -> {
                    val gen = synchronized(sessionLock) {
                        stopped = true
                        ++generation
                    }
                    stopStream(gen, result)
                }
                "clearCache" -> {
                    val gen = synchronized(sessionLock) {
                        stopped = true
                        ++generation
                    }
                    stopStream(gen, result)
                }
                else -> result.notImplemented()
            }
        }
        events.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(args: Any?, sink: EventChannel.EventSink?) {
                eventSink = sink
            }
            override fun onCancel(args: Any?) {
                eventSink = null
            }
        })
    }

    private fun emit(map: Map<String, Any?>) {
        main.post { eventSink?.success(map) }
    }

    private fun emitState(
        id: String,
        state: String,
        bufferPct: Double = 0.0,
        peers: Int = 0,
        downSpeed: Long = 0,
        upSpeed: Long = 0,
        error: String? = null,
    ) = emit(
        mapOf(
            "id" to id,
            "state" to state,
            "bufferPct" to bufferPct,
            "peers" to peers,
            "downSpeedBps" to downSpeed,
            "upSpeedBps" to upSpeed,
            "error" to error,
        ),
    )

    private fun isMetered(): Boolean {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE)
            as? android.net.ConnectivityManager
        return cm?.isActiveNetworkMetered == true
    }

    private fun startStream(
        gen: Int,
        uri: String,
        requestedFileIndex: Int?,
        requestedEpisode: Int?,
        result: MethodChannel.Result,
    ) {
        // Everything network/IO happens off the platform thread.
        // [gen] was assigned synchronously in the handler; if a
        // stop (or newer start) was acknowledged before this
        // thread ran, the generation is already stale and the
        // thread aborts before creating a session or contacting
        // peers (ronde 58 re-review HIGH 2).
        Thread {
            val s: SessionManager
            try {
                synchronized(sessionLock) {
                    if (gen != generation || stopped) {
                        throw IllegalStateException("stopped")
                    }
                    stopInternalLocked() // one stream at a time
                    stopped = false
                    s = SessionManager()
                    s.start()
                    session = s
                    sessionGeneration = gen
                }

                val saveDir = File(context.cacheDir, "torrents").apply { mkdirs() }

                // Resolve metadata: a magnet fetches it from peers; a .torrent
                // url is downloaded directly. libtorrent4j's download() needs a
                // TorrentInfo, so metadata comes first.
                // Re-check immediately before peer/metadata
                // contact: a stop acknowledged while this thread
                // was being scheduled must not be followed by
                // fetchMagnet or a metadata fetch.
                synchronized(sessionLock) {
                    if (gen != generation || stopped) {
                        throw IllegalStateException("stopped")
                    }
                }
                val ti: TorrentInfo = if (uri.startsWith("magnet:", ignoreCase = true)) {
                    // Rebuilt from validated parts: public-host
                    // trackers only, no direct peer addresses
                    // (ronde 58 review MEDIUM 5).
                    val sanitized = TorrentPolicy.sanitizeMagnet(uri)
                        ?: throw IllegalStateException("bad_magnet")
                    val data = s.fetchMagnet(sanitized, 45, saveDir)
                        ?: throw IllegalStateException("no_metadata")
                    TorrentInfo(data)
                } else {
                    TorrentInfo(TorrentMetadataFetch.fetch(uri))
                }
                // Stop (or a newer start) landed while metadata
                // resolved: abort before any download/peer work.
                // The check and download() are atomic under
                // sessionLock (ronde 58 review MEDIUM 4): stop
                // either lands first (no download ever starts) or
                // waits, then tears the just-added torrent down
                // with the session — no orphan server, no success
                // after stop-ack.
                val id = ti.infoHash().toString()
                synchronized(sessionLock) {
                    if (gen != generation || stopped) {
                        throw IllegalStateException("stopped")
                    }
                    activeId = id
                    s.download(ti, saveDir)
                }
                emitState(id, "finding")

                // Grab the handle once it's valid.
                var found: TorrentHandle? = null
                val hDeadline = System.currentTimeMillis() + 15_000
                while ((found == null || !found.isValid) &&
                    System.currentTimeMillis() < hDeadline && !stopped &&
                    gen == generation
                ) {
                    found = s.find(ti.infoHash())
                    if (found == null || !found.isValid) Thread.sleep(200)
                }
                val h = found?.takeIf { it.isValid } ?: throw IllegalStateException("no_handle")
                synchronized(sessionLock) {
                    if (gen != generation || stopped) {
                        throw IllegalStateException("stopped")
                    }
                    handle = h
                }

                // Sequential download for smooth streaming.
                h.setFlags(TorrentFlags.SEQUENTIAL_DOWNLOAD)

                // Keep explicit addon file choices, including
                // index zero; a magnet `so=` counts when no
                // explicit index was passed. Batch torrents
                // select the requested episode's file.
                val files = ti.files()
                val magnetFileIndex = Regex("""[?&]so=(\d+)""")
                    .find(uri)?.groupValues?.get(1)?.toIntOrNull()
                val fileIndex = TorrentFileSelection.select(
                    files.numFiles(),
                    requestedFileIndex ?: magnetFileIndex,
                    requestedEpisode,
                    { files.fileSize(it) },
                    { files.filePath(it) },
                )
                for (i in 0 until files.numFiles()) {
                    h.filePriority(i, if (i == fileIndex) Priority.DEFAULT else Priority.IGNORE)
                }

                val pieceLen = ti.pieceLength().toLong()
                val fileOffset = files.fileOffset(fileIndex)
                val fileSize = files.fileSize(fileIndex)
                val fullPath = TorrentFileSelection.fileInside(
                    saveDir, files.filePath(fileIndex),
                )
                val firstPiece = (fileOffset / pieceLen).toInt()
                val lastPiece = ((fileOffset + fileSize - 1) / pieceLen).toInt()

                emitState(id, "buffering")
                // Prioritise the HEAD so playback starts quickly, AND the TAIL:
                // MKV (SubsPlease) keeps its seek index (Cues/SeekHead) — and MP4
                // its moov atom — near the END of the file, which the player reads
                // right after opening. Without the tail, seeking never works and the
                // player stalls waiting for an index that only arrives after a full
                // sequential download. Piece deadlines fetch these from peers ASAP,
                // ahead of the in-order body.
                val headPieces = minOf(8, lastPiece - firstPiece + 1)
                for (p in firstPiece until firstPiece + headPieces) {
                    h.piecePriority(p, Priority.TOP_PRIORITY)
                    h.setPieceDeadline(p, 2000 + (p - firstPiece) * 400)
                }
                val tailPieces = minOf(4, lastPiece - firstPiece + 1)
                for (p in (lastPiece - tailPieces + 1)..lastPiece) {
                    if (p >= firstPiece) {
                        h.piecePriority(p, Priority.TOP_PRIORITY)
                        h.setPieceDeadline(p, 3000)
                    }
                }
                // Progress poller.
                poller = Thread {
                    while (!stopped && gen == generation) {
                        try {
                            val st = h.status()
                            emitState(
                                id,
                                if (h.havePiece(firstPiece)) "ready" else "buffering",
                                bufferPct = st.progress().toDouble(),
                                peers = st.numPeers(),
                                downSpeed = st.downloadRate().toLong(),
                                upSpeed = st.uploadRate().toLong(),
                            )
                            Thread.sleep(1_000)
                        } catch (_: Throwable) {
                            break
                        }
                    }
                }.also { it.isDaemon = true; it.start() }

                // Wait for the head buffer before returning a playable url.
                val bufDeadline = System.currentTimeMillis() + 60_000
                while (!h.havePiece(firstPiece) && System.currentTimeMillis() < bufDeadline && !stopped && gen == generation) {
                    Thread.sleep(300)
                }
                if (stopped || gen != generation) {
                    throw IllegalStateException("stopped")
                }

                val srv = StreamServer(h, fullPath, fileOffset, fileSize, pieceLen, gen)
                srv.start(NanoHTTPD.SOCKET_READ_TIMEOUT, true)
                val localUrl = "http://127.0.0.1:${srv.listeningPort}/stream"
                // Assignment and the success post are atomic
                // under sessionLock: if stop landed first this
                // start errors and the server is closed; if this
                // lands first, success is enqueued before any
                // stop-ack can be.
                synchronized(sessionLock) {
                    if (gen != generation || stopped) {
                        try { srv.stop() } catch (_: Throwable) {}
                        throw IllegalStateException("stopped")
                    }
                    server = srv
                    main.post {
                        result.success(mapOf("id" to id, "localUrl" to localUrl))
                    }
                }
                if (gen == generation && !stopped) {
                    emitState(id, "ready", peers = h.status().numPeers())
                }
            } catch (e: Throwable) {
                // Only tear down when this start is still the
                // current generation; a stale start must not
                // kill the newer session that replaced it. The
                // error emit is decided under the same lock so a
                // stale start cannot paint an error over a newer
                // session.
                var errorId: String? = null
                val reportError = synchronized(sessionLock) {
                    if (gen == generation) {
                        errorId = activeId
                        stopInternalLocked()
                        true
                    } else {
                        false
                    }
                }
                if (reportError) {
                    emitState(errorId ?: "", "error", error = e.message)
                }
                main.post { result.error("torrent_error", e.message, null) }
            }
        }.also { it.isDaemon = true }.start()
    }

    private fun stopStream(gen: Int, result: MethodChannel.Result) {
        // [gen] was assigned synchronously in the handler, so
        // any start still in flight is already stale. This
        // thread only does the heavy teardown, and only of a
        // session created at or before [gen]: a newer start's
        // session is never torn down by a delayed stop.
        Thread {
            synchronized(sessionLock) {
                if (sessionGeneration <= gen) stopInternalLocked()
            }
            main.post { result.success(null) }
        }.also { it.isDaemon = true }.start()
    }

    private fun stopInternalLocked() {
        stopped = true
        try { server?.stop() } catch (_: Throwable) {}
        server = null
        try {
            val s = session
            val h = handle
            if (s != null && h != null) s.remove(h)
        } catch (_: Throwable) {}
        try { session?.stop() } catch (_: Throwable) {}
        // Delete buffered pieces.
        try { File(context.cacheDir, "torrents").deleteRecursively() } catch (_: Throwable) {}
        handle = null
        session = null
        activeId = null
        poller = null
    }

    /**
     * Serves the target file over HTTP with Range support. A range request
     * bumps the covering pieces' priority and blocks (polling havePiece) until
     * the requested bytes are downloaded, so mpv can seek anywhere.
     */
    private inner class StreamServer(
        private val h: TorrentHandle,
        private val file: File,
        private val fileOffset: Long,
        private val fileSize: Long,
        private val pieceLen: Long,
        private val gen: Int,
    ) : NanoHTTPD("127.0.0.1", 0) {

        override fun serve(session: IHTTPSession): Response {
            val rangeHeader = session.headers["range"]
            var start = 0L
            var end = fileSize - 1
            if (rangeHeader != null && rangeHeader.startsWith("bytes=")) {
                val spec = rangeHeader.substring(6).split("-")
                start = spec.getOrNull(0)?.toLongOrNull() ?: 0L
                end = spec.getOrNull(1)?.toLongOrNull() ?: (fileSize - 1)
            }
            if (start < 0) start = 0
            if (end >= fileSize) end = fileSize - 1
            val length = end - start + 1

            val stream = PieceInputStream(start, end)
            val status = if (rangeHeader != null) Response.Status.PARTIAL_CONTENT else Response.Status.OK
            val res = newFixedLengthResponse(status, "video/mp4", stream, length)
            res.addHeader("Accept-Ranges", "bytes")
            if (rangeHeader != null) {
                res.addHeader("Content-Range", "bytes $start-$end/$fileSize")
            }
            return res
        }

        private val lastPieceIdx = ((fileOffset + fileSize - 1) / pieceLen).toInt()

        /** Blocks per-piece until the bytes it covers are downloaded. */
        private inner class PieceInputStream(start: Long, private val end: Long) : InputStream() {
            private var pos = start

            // mpv abandons a range connection when the user seeks; NanoHTTPD then
            // closes this stream. Without noticing, the serving thread would stay
            // blocked in [ensure] until its target piece lands — piling up threads
            // on rapid fast-forward. This flag lets an abandoned read bail at once.
            @Volatile
            private var closed = false
            private val raf = RandomAccessFile(file, "r").also { it.seek(start) }

            private fun ensure(bytePosInFile: Long) {
                val piece = ((fileOffset + bytePosInFile) / pieceLen).toInt()
                if (h.havePiece(piece)) return
                // Deadline-request the target piece + a small read-ahead window so a
                // SEEK fetches those pieces from peers immediately, OVERRIDING the
                // in-order sequential download. Without deadlines a forward seek has
                // to wait for every intervening piece first (the "finding peers on
                // fast-forward" the user saw).
                val window = 6
                for (p in piece..minOf(piece + window, lastPieceIdx)) {
                    h.piecePriority(p, Priority.TOP_PRIORITY)
                    h.setPieceDeadline(p, 500 + (p - piece) * 350)
                }
                while (!stopped && gen == generation && !closed && !h.havePiece(piece)) {
                    Thread.sleep(120)
                }
            }

            override fun read(): Int {
                if (pos > end || closed) return -1
                ensure(pos)
                if (closed) return -1
                raf.seek(pos)
                val b = raf.read()
                if (b >= 0) pos++
                return b
            }

            override fun read(b: ByteArray, off: Int, len: Int): Int {
                if (pos > end || closed) return -1
                ensure(pos)
                if (closed) return -1
                // Read only within the current piece to keep piece-blocking tight.
                val pieceEnd = ((fileOffset + pos) / pieceLen + 1) * pieceLen - fileOffset
                val maxHere = minOf(len.toLong(), pieceEnd - pos, end - pos + 1).toInt()
                raf.seek(pos)
                val n = raf.read(b, off, maxHere.coerceAtLeast(1))
                if (n > 0) pos += n
                return n
            }

            override fun close() {
                closed = true
                try { raf.close() } catch (_: Throwable) {}
            }
        }
    }
}
