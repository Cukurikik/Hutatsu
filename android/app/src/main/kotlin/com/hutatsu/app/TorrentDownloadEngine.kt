package com.hutatsu.app

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.libtorrent4j.Priority
import org.libtorrent4j.SessionManager
import org.libtorrent4j.TorrentHandle
import org.libtorrent4j.TorrentInfo
import java.io.File
import org.json.JSONObject

/**
 * Native torrent DOWNLOAD engine (offline save). Completely separate
 * from [TorrentEngine] (streaming): its own [SessionManager], its own
 * channels. Downloads the selected video file of a torrent (explicit
 * index, the requested episode's file in a batch, else the largest
 * video) and copies it to the user's SAF folder when one is chosen.
 *
 * Lifecycle invariants (ronde 58 review HIGH 2/3):
 *  - Every download is registered in [jobs] with a generation
 *    BEFORE metadata fetch, so cancel/pause during the (up to
 *    60 s) fetchMagnet window invalidate the start thread: it
 *    aborts before `download()`, priorities, resume, or copy,
 *    and removes the fetched torrent from the session.
 *  - Nothing resumes at engine creation. Boot/profile-return
 *    resume is a Dart-gated call ([resumePersisted]) that only
 *    revives entries persisted as active/profile-paused under
 *    the current profile; user-paused, consent-revoked, legacy,
 *    and other-profile entries stay parked.
 *  - Pause-all (consent revoke / profile switch) stops every
 *    active download and parks its persisted state; when no
 *    download is active the session itself stops, closing peer
 *    connections and the listening socket.
 *  - Magnets are rebuilt from validated parts (public-host
 *    trackers only, no direct peer addresses) and .torrent URLs
 *    go through the public-https redirect-validating fetch.
 *
 * Channel `com.hutatsu.app/torrent_download`:
 *   enqueue {id, uri, saveTreeUri, allowMobileData, profileId,
 *            fileIndex?, episode?} -> null
 *   pause/cancel {id} -> null
 *   resume {id, profileId} -> null | error
 *   pauseAll {reason: revoke|profile} -> null
 *   resumePersisted {profileId} -> [running ids]
 * Events `.../torrent_download/events`:
 *   {id, status, progress, peers, downSpeedBps, filePath?, error?}
 *   status in queued|downloading|copying|done|failed|paused
 */
class TorrentDownloadEngine(
    private val context: Context,
    messenger: BinaryMessenger,
) {
    private val method = MethodChannel(messenger, "com.hutatsu.app/torrent_download")
    private val events = EventChannel(messenger, "com.hutatsu.app/torrent_download/events")
    private val main = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null

    private val lock = Any()
    private var session: SessionManager? = null

    private class Job(
        val id: String,
        val uri: String,
        val treeUri: String?,
        val allowMobile: Boolean,
        val fileIndex: Int?,
        val episode: Int?,
        var profile: String?,
        var state: String,
    ) {
        var generation = 0
        var handle: TorrentHandle? = null
        var starting = false
        var infoHashHex: String? = null
        var selectedFile: Int? = null
    }

    /** All known downloads, registered before any peer contact. Guarded by [lock]. */
    private val jobs = HashMap<String, Job>()
    /** Ids waiting for a free slot. Guarded by [lock]. */
    private val pending = ArrayDeque<String>()
    /**
     * Completion copies running, id -> the exact job. Identity
     * matters: a stale completion must not clear a successor
     * job's marker after cancel + re-enqueue of the same id
     * (ronde 58 re-review MEDIUM 6). Guarded by [lock].
     */
    private val completing = HashMap<String, Job>()
    @Volatile private var poller: Thread? = null

    init {
        method.setMethodCallHandler { call, result ->
            when (call.method) {
                "enqueue" -> {
                    val id = call.argument<String>("id")
                    val uri = call.argument<String>("uri")
                    val tree = call.argument<String>("saveTreeUri")
                    val allowMobile = call.argument<Boolean>("allowMobileData") ?: false
                    val profile = call.argument<String>("profileId")
                    val fileIndex = (call.argument<Number>("fileIndex"))?.toInt()
                    val episode = (call.argument<Number>("episode"))?.toInt()
                    if (id.isNullOrBlank() || uri.isNullOrBlank()) {
                        result.error("bad_args", "id + uri required", null)
                    } else if (isMetered() && !allowMobile) {
                        result.error("wifi_only", "Torrents are set to Wi-Fi only", null)
                    } else {
                        enqueue(id, uri, tree, allowMobile, fileIndex, episode, profile)
                        result.success(null)
                    }
                }
                "pause" -> { call.argument<String>("id")?.let(::pause); result.success(null) }
                "resume" -> {
                    val id = call.argument<String>("id")
                    val profile = call.argument<String>("profileId") ?: ""
                    val error = if (id == null) "bad_args" else resume(id, profile)
                    if (error == null) {
                        result.success(null)
                    } else {
                        result.error(error, error, null)
                    }
                }
                "cancel" -> { call.argument<String>("id")?.let(::cancel); result.success(null) }
                "pauseAll" -> {
                    pauseAll(call.argument<String>("reason") ?: "revoke")
                    result.success(null)
                }
                "resumePersisted" -> {
                    val profile = call.argument<String>("profileId") ?: ""
                    result.success(resumePersisted(profile))
                }
                else -> result.notImplemented()
            }
        }
        events.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(args: Any?, sink: EventChannel.EventSink?) { eventSink = sink }
            override fun onCancel(args: Any?) { eventSink = null }
        })
        // Deliberately NO resume here: Dart checks per-profile
        // consent first, then calls resumePersisted. A download
        // persisted by a profile that never consented (or whose
        // consent was revoked, or that the user paused) must not
        // contact peers just because the app launched.
    }

    private fun isMetered(): Boolean {
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE)
            as? android.net.ConnectivityManager
        return cm?.isActiveNetworkMetered == true
    }

    private fun emit(
        id: String, status: String, progress: Double = 0.0, peers: Int = 0,
        downSpeed: Long = 0, upSpeed: Long = 0, filePath: String? = null, error: String? = null,
    ) = main.post {
        eventSink?.success(
            mapOf(
                "id" to id, "status" to status, "progress" to progress,
                "peers" to peers, "downSpeedBps" to downSpeed, "upSpeedBps" to upSpeed,
                "filePath" to filePath, "error" to error,
            ),
        )
    }

    private fun saveDir(id: String): File {
        val parent = File(context.filesDir, "torrent_downloads")
        val dir = File(parent, TorrentPolicy.safeDirName(id))
        // Belt over safeDirName: the directory must be a direct
        // child of torrent_downloads, so a deleteRecursively on
        // it can never climb out (ronde 58 re-review MEDIUM 7).
        check(dir.canonicalFile.parentFile == parent.canonicalFile) {
            "unsafe download dir"
        }
        return dir
    }

    /**
     * The session for a start thread, or null when the job lost
     * its generation before the thread was scheduled (pause /
     * cancel / revoke / profile switch acknowledged first).
     * The currency check and session creation are atomic under
     * [lock], so an acknowledged stop is never followed by a
     * fresh session + peer contact (ronde 58 re-review HIGH 2).
     */
    private fun ensureSession(job: Job, generation: Int): SessionManager? =
        synchronized(lock) {
            if (!isCurrentLocked(job, generation)) {
                null
            } else {
                var s = session
                if (s == null) {
                    s = SessionManager()
                    s.start()
                    session = s
                    startPollerLocked()
                }
                s
            }
        }

    private fun ensureService() {
        try {
            ContextCompat.startForegroundService(
                context, Intent(context, TorrentDownloadService::class.java),
            )
        } catch (_: Throwable) {}
    }

    private fun maybeStopService() {
        val anyActive = synchronized(lock) {
            jobs.values.any { it.state == TorrentPolicy.STATE_ACTIVE }
        }
        if (!anyActive) {
            try {
                context.stopService(Intent(context, TorrentDownloadService::class.java))
            } catch (_: Throwable) {}
        }
    }

    /** Downloads occupying a slot (starting or with a handle). Caller holds [lock]. */
    private fun activeCountLocked(): Int = jobs.values.count {
        it.state == TorrentPolicy.STATE_ACTIVE && (it.starting || it.handle != null)
    }

    private fun isCurrentLocked(job: Job, generation: Int): Boolean =
        TorrentPolicy.isStartCurrent(
            registered = jobs[job.id] === job,
            jobGeneration = job.generation,
            generation = generation,
            state = job.state,
        )

    private fun enqueue(
        id: String, uri: String, treeUri: String?, allowMobile: Boolean,
        fileIndex: Int?, episode: Int?, profile: String?,
    ) {
        synchronized(lock) {
            val existing = jobs[id]
            if (existing != null &&
                existing.state == TorrentPolicy.STATE_ACTIVE
            ) {
                return // already queued/starting/downloading
            }
            if (existing != null) {
                // Re-download of a parked entry: invalidate any
                // stale start thread and drop its old handle.
                existing.generation++
                removeHandleLocked(existing)
                pending.remove(id)
            }
            val job = Job(
                id, uri, treeUri, allowMobile, fileIndex, episode,
                profile, TorrentPolicy.STATE_ACTIVE,
            )
            jobs[id] = job
            persist(job)
            if (activeCountLocked() >= MAX_ACTIVE) {
                pending.addLast(id)
                emit(id, "queued")
            } else {
                startDownloadLocked(job)
            }
        }
    }

    /** Caller holds [lock]; [job] is ACTIVE and registered. */
    private fun startDownloadLocked(job: Job) {
        job.starting = true
        val generation = job.generation
        emit(job.id, "downloading")
        ensureService()
        Thread { runStart(job, generation) }
            .also { it.isDaemon = true }
            .start()
    }

    private fun runStart(job: Job, generation: Int) {
        var sessionRef: SessionManager? = null
        var infoRef: TorrentInfo? = null
        try {
            // Pre-start race (ronde 58 re-review HIGH 2): pause /
            // cancel / revoke / profile switch may have been
            // acknowledged before this thread was even scheduled.
            // Check currency before creating a session, and again
            // immediately before fetchMagnet / the .torrent
            // metadata fetch, so an acknowledged stop is never
            // followed by peer or metadata contact.
            val s = ensureSession(job, generation)
            if (s == null) {
                onStaleStart(job)
                return
            }
            sessionRef = s
            val dir = saveDir(job.id).apply { mkdirs() }
            val ti: TorrentInfo = if (job.uri.startsWith("magnet:", true)) {
                val sanitized = TorrentPolicy.sanitizeMagnet(job.uri)
                    ?: throw IllegalStateException("bad_magnet")
                val current = synchronized(lock) {
                    if (isCurrentLocked(job, generation)) {
                        job.infoHashHex =
                            TorrentPolicy.magnetInfoHashHex(job.uri)
                        true
                    } else {
                        false
                    }
                }
                if (!current) {
                    onStaleStart(job)
                    return
                }
                val data = s.fetchMagnet(sanitized, 60, dir)
                    ?: throw IllegalStateException("no_metadata")
                TorrentInfo(data)
            } else {
                val current = synchronized(lock) {
                    isCurrentLocked(job, generation)
                }
                if (!current) {
                    onStaleStart(job)
                    return
                }
                TorrentInfo(TorrentMetadataFetch.fetch(job.uri))
            }
            // Cancel/pause/revoke/profile-switch during metadata
            // fetch: abort BEFORE download() adds peer work, and
            // remove the torrent fetchMagnet added to the session.
            infoRef = ti
            val proceed = synchronized(lock) {
                if (!isCurrentLocked(job, generation)) {
                    removeFetchedLocked(job, s, ti, generation)
                    false
                } else {
                    job.infoHashHex = ti.infoHash().toString()
                    s.download(ti, dir)
                    true
                }
            }
            if (!proceed) {
                onStaleStart(job)
                return
            }
            var found: TorrentHandle? = null
            val deadline = System.currentTimeMillis() + 20_000
            while ((found == null || !found.isValid) &&
                System.currentTimeMillis() < deadline
            ) {
                val current = synchronized(lock) { isCurrentLocked(job, generation) }
                if (!current) {
                    synchronized(lock) { removeFetchedLocked(job, s, ti, generation) }
                    onStaleStart(job)
                    return
                }
                found = s.find(ti.infoHash())
                if (found == null || !found.isValid) Thread.sleep(200)
            }
            val handle = found?.takeIf { it.isValid }
                ?: throw IllegalStateException("no_handle")

            // Download ONLY the selected video file: explicit
            // index, else the requested episode's file in a
            // batch, else the largest video.
            val files = ti.files()
            val magnetFileIndex = Regex("[?&]so=(\\d+)")
                .find(job.uri)?.groupValues?.get(1)?.toIntOrNull()
            val idx = TorrentFileSelection.select(
                files.numFiles(),
                job.fileIndex ?: magnetFileIndex,
                job.episode,
                { files.fileSize(it) },
                { files.filePath(it) },
            )
            val started = synchronized(lock) {
                if (!isCurrentLocked(job, generation)) {
                    removeFetchedLocked(job, s, ti, generation)
                    false
                } else {
                    job.handle = handle
                    job.selectedFile = idx
                    for (i in 0 until files.numFiles()) {
                        handle.filePriority(
                            i,
                            if (i == idx) Priority.DEFAULT else Priority.IGNORE,
                        )
                    }
                    handle.resume()
                    true
                }
            }
            if (!started) onStaleStart(job)
        } catch (t: Throwable) {
            val current = synchronized(lock) {
                // A failed start (bad episode file, no handle,
                // metadata error) must not leave the torrent in
                // the session downloading/seeding ownerless.
                val s = sessionRef
                if (s != null) {
                    val ti = infoRef
                    if (ti != null) {
                        removeFetchedLocked(job, s, ti, generation)
                    } else {
                        removeHandleLocked(job)
                    }
                }
                if (isCurrentLocked(job, generation)) {
                    jobs.remove(job.id)
                    pending.remove(job.id)
                    unpersist(job.id)
                    true
                } else {
                    false
                }
            }
            if (current) emit(job.id, "failed", error = t.message)
        } finally {
            synchronized(lock) {
                if (jobs[job.id] === job && job.generation == generation) {
                    job.starting = false
                }
            }
            startNext()
            stopSessionIfIdle()
        }
    }

    /**
     * A start thread that lost its generation: a cancelled
     * entry loses its dir — but only when no successor job has
     * re-registered the same deterministic id meanwhile, or
     * the stale thread would delete the new job's directory
     * mid-download (ronde 58 re-review MEDIUM 6).
     */
    private fun onStaleStart(job: Job) {
        val orphaned = synchronized(lock) { jobs[job.id] == null }
        if (orphaned) {
            try { saveDir(job.id).deleteRecursively() } catch (_: Throwable) {}
        }
    }

    /**
     * Whether another ACTIVE job still needs [job]'s torrent
     * (same info hash, e.g. two episodes of one batch). Caller
     * holds [lock]. Identity, not generation numbers, decides:
     * two jobs can both sit at generation 0 (ronde 58
     * re-review MEDIUM 6).
     */
    private fun neededByOtherLocked(job: Job): Boolean {
        val hash = job.infoHashHex ?: return false
        return jobs.values.any {
            it !== job &&
                it.state == TorrentPolicy.STATE_ACTIVE &&
                it.infoHashHex == hash
        }
    }

    /**
     * Remove a metadata-fetched torrent from the session unless a
     * current download still needs it: this job under a newer
     * generation (resume-during-fetch), or a DIFFERENT active
     * job with the same hash. Caller holds [lock].
     */
    private fun removeFetchedLocked(
        job: Job, s: SessionManager, ti: TorrentInfo, generation: Int,
    ) {
        val hash = ti.infoHash().toString()
        val needed = jobs.values.any {
            it.state == TorrentPolicy.STATE_ACTIVE &&
                it.infoHashHex == hash &&
                (it !== job || it.generation != generation)
        }
        if (needed) return
        try {
            s.find(ti.infoHash())?.let { s.remove(it) }
        } catch (_: Throwable) {}
    }

    /**
     * Remove [job]'s handle (or its fetched torrent) from the
     * session — unless another active job shares the hash and
     * still needs the torrent; cancelling one episode of a
     * batch must not pull the torrent from under the other
     * (ronde 58 re-review MEDIUM 6). Caller holds [lock].
     */
    private fun removeHandleLocked(job: Job) {
        val s = session ?: return
        val handle = job.handle
        job.handle = null
        if (neededByOtherLocked(job)) return
        try {
            if (handle != null) {
                s.remove(handle)
            } else if (job.infoHashHex != null) {
                val hash = job.infoHashHex
                if (hash != null) {
                    s.find(org.libtorrent4j.Sha1Hash.parseHex(hash))
                        ?.let { s.remove(it) }
                }
            }
        } catch (_: Throwable) {}
    }

    /** One shared 1s poller: progress + completion for active handles. */
    private fun startPollerLocked() {
        if (poller != null) return
        val thread = Thread {
            try {
                while (session != null) {
                    try {
                        val snapshot = synchronized(lock) {
                            jobs.values
                                .filter {
                                    it.state == TorrentPolicy.STATE_ACTIVE &&
                                        it.handle != null
                                }
                                .map { it.id to it.handle!! }
                        }
                        for ((id, h) in snapshot) {
                            if (!h.isValid) continue
                            val st = h.status()
                            if (st.isFinished || st.isSeeding) {
                                onComplete(id, h)
                            } else {
                                emit(
                                    id, "downloading",
                                    progress = st.progress().toDouble(),
                                    peers = st.numPeers(),
                                    downSpeed = st.downloadRate().toLong(),
                                    upSpeed = st.uploadRate().toLong(),
                                )
                            }
                        }
                        Thread.sleep(1_000)
                    } catch (_: InterruptedException) {
                        break
                    } catch (_: Throwable) { /* keep polling */ }
                }
            } finally {
                synchronized(lock) {
                    if (poller === Thread.currentThread()) {
                        poller = null
                        // A new session may have started while this
                        // poller was exiting; never leave it
                        // without a progress/completion poller.
                        if (session != null) startPollerLocked()
                    }
                }
            }
        }
        poller = thread
        thread.isDaemon = true
        thread.start()
    }

    /** Target file finished: copy out, stop seeding, forget the job. */
    private fun onComplete(id: String, h: TorrentHandle) {
        val job: Job
        val generation: Int
        synchronized(lock) {
            val found = jobs[id] ?: return
            if (found.state != TorrentPolicy.STATE_ACTIVE || found.handle !== h) {
                return
            }
            if (completing.containsKey(id)) return
            completing[id] = found
            job = found
            generation = found.generation
        }
        try {
            emit(id, "copying", progress = 1.0)
            val ti = h.torrentFile()
            val files = ti.files()
            val idx = job.selectedFile ?: TorrentFileSelection.select(
                files.numFiles(), null, null,
                { files.fileSize(it) }, { files.filePath(it) },
            )
            val dir = saveDir(id)
            val file = TorrentFileSelection.fileInside(dir, files.filePath(idx))
            // Cancel/pause landed while finishing: do not copy,
            // do not emit done.
            val proceed = synchronized(lock) {
                if (isCurrentLocked(job, generation)) {
                    // Stop seeding — unless another active job
                    // shares this torrent and still needs it.
                    if (!neededByOtherLocked(job)) {
                        try { h.pause() } catch (_: Throwable) {}
                    }
                    true
                } else {
                    false
                }
            }
            if (!proceed) return
            val treeUri = job.treeUri
            val finalPath = if (treeUri != null) {
                val uri = copyToTree(file, treeUri, file.name)
                // Delete the staging dir only while it is still
                // THIS job's: cancel + re-enqueue of the same id
                // during the copy makes it the successor's dir
                // (ronde 58 re-review MEDIUM 6).
                synchronized(lock) {
                    if (jobs[id] === job) {
                        try { dir.deleteRecursively() } catch (_: Throwable) {}
                    }
                }
                uri
            } else {
                file.absolutePath
            }
            val stillCurrent = synchronized(lock) { isCurrentLocked(job, generation) }
            if (stillCurrent) emit(id, "done", progress = 1.0, filePath = finalPath)
        } catch (t: Throwable) {
            val current = synchronized(lock) { isCurrentLocked(job, generation) }
            if (current) emit(id, "failed", error = t.message)
        } finally {
            synchronized(lock) {
                if (completing[id] === job) completing.remove(id)
                if (jobs[id] === job && job.generation == generation) {
                    jobs.remove(id)
                    unpersist(id)
                }
            }
            startNext()
            stopSessionIfIdle()
        }
    }

    /** Stream [src] into the SAF tree [treeUri] as [name]; returns the child URI. */
    private fun copyToTree(src: File, treeUri: String, name: String): String {
        val tree = android.net.Uri.parse(treeUri)
        val dirDocId = android.provider.DocumentsContract.getTreeDocumentId(tree)
        val dirUri = android.provider.DocumentsContract
            .buildDocumentUriUsingTree(tree, dirDocId)
        val mime = when {
            name.endsWith(".mkv", true) -> "video/x-matroska"
            name.endsWith(".webm", true) -> "video/webm"
            name.endsWith(".avi", true) -> "video/x-msvideo"
            else -> "video/mp4"
        }
        val childUri = android.provider.DocumentsContract.createDocument(
            context.contentResolver, dirUri, mime, name,
        ) ?: throw IllegalStateException("could not create file in folder")
        context.contentResolver.openOutputStream(childUri)?.use { out ->
            src.inputStream().use { it.copyTo(out, 1 shl 16) }
        } ?: throw IllegalStateException("could not open output")
        return childUri.toString()
    }

    private fun pause(id: String) {
        synchronized(lock) {
            val job = jobs[id]
            if (job == null) {
                // Persisted-only entry (e.g. after relaunch):
                // park it so boot resume cannot revive it.
                loadPersisted(id)?.let { entry ->
                    entry.state = TorrentPolicy.STATE_PAUSED
                    persist(entry)
                }
            } else if (job.state == TorrentPolicy.STATE_ACTIVE) {
                job.state = TorrentPolicy.STATE_PAUSED
                job.generation++
                pending.remove(id)
                if (job.handle != null) {
                    // Pausing a shared handle would pause the
                    // other active job on the same hash too.
                    if (!neededByOtherLocked(job)) {
                        try { job.handle?.pause() } catch (_: Throwable) {}
                    }
                } else {
                    // Still fetching metadata: pull the torrent
                    // out of the session now instead of letting
                    // fetchMagnet keep contacting peers until it
                    // returns (the stale start thread then aborts).
                    removeHandleLocked(job)
                }
                persist(job)
            }
            emit(id, "paused")
        }
        startNext()
        stopSessionIfIdle()
    }

    /** Returns an error code, or null when the resume was accepted. */
    private fun resume(id: String, profile: String): String? {
        synchronized(lock) {
            var job = jobs[id]
            if (job == null) {
                val entry = loadPersisted(id) ?: return "unknown_download"
                if (!TorrentPolicy.canManualResume(entry.profile, profile)) {
                    return "profile_mismatch"
                }
                if (isMetered() && !entry.allowMobile) return "wifi_only"
                entry.profile = profile
                jobs[id] = entry
                job = entry
            } else {
                if (!TorrentPolicy.canManualResume(job.profile, profile)) {
                    return "profile_mismatch"
                }
                if (isMetered() && !job.allowMobile) return "wifi_only"
                if (job.profile == null) job.profile = profile
            }
            if (job.state == TorrentPolicy.STATE_ACTIVE &&
                (job.starting || job.handle != null || pending.contains(id))
            ) {
                emit(id, "downloading")
                return null
            }
            job.state = TorrentPolicy.STATE_ACTIVE
            job.generation++
            persist(job)
            val handle = job.handle
            if (handle != null && handle.isValid) {
                try { handle.resume() } catch (_: Throwable) {}
                emit(id, "downloading")
            } else if (job.starting || activeCountLocked() < MAX_ACTIVE) {
                // Starting covers resume-during-metadata-fetch:
                // the stale thread aborts, this generation runs.
                startDownloadLocked(job)
            } else {
                pending.addLast(id)
                emit(id, "queued")
            }
            return null
        }
    }

    private fun cancel(id: String) {
        synchronized(lock) {
            val job = jobs.remove(id)
            pending.remove(id)
            if (job != null && completing[id] === job) completing.remove(id)
            if (job != null) {
                job.generation++
                job.state = TorrentPolicy.STATE_PAUSED
                removeHandleLocked(job)
            }
            unpersist(id)
            try { saveDir(id).deleteRecursively() } catch (_: Throwable) {}
        }
        startNext()
        stopSessionIfIdle()
    }

    /**
     * Stop every active download now. `revoke` parks entries as
     * user-paused (explicit resume after re-consent only);
     * `profile` parks them as profile-paused (auto-resume only
     * when the same profile returns, still consented).
     */
    private fun pauseAll(reason: String) {
        synchronized(lock) {
            val parked = if (reason == "profile") {
                TorrentPolicy.STATE_PROFILE_PAUSED
            } else {
                TorrentPolicy.STATE_PAUSED
            }
            for (job in jobs.values) {
                // Revoke also demotes profile-paused entries to
                // user-paused: after re-consent they must need an
                // explicit resume, not revive on profile return.
                val demote = reason != "profile" &&
                    job.state == TorrentPolicy.STATE_PROFILE_PAUSED
                if (job.state != TorrentPolicy.STATE_ACTIVE && !demote) {
                    continue
                }
                job.state = parked
                job.generation++
                if (job.handle != null) {
                    if (!neededByOtherLocked(job)) {
                        try { job.handle?.pause() } catch (_: Throwable) {}
                    }
                } else {
                    removeHandleLocked(job)
                }
                persist(job)
                emit(job.id, "paused")
            }
            pending.clear()
            // Persisted-only entries (never loaded this launch,
            // e.g. boot on a metered network left them active in
            // prefs) park too (ronde 58 re-review MEDIUM 3):
            // otherwise revoke + re-consent + a Wi-Fi launch
            // would auto-resume them with no explicit resume.
            val ids = (prefs().getStringSet("ids", emptySet())
                ?: emptySet()).toList()
            for (id in ids) {
                if (jobs.containsKey(id)) continue
                val entry = loadPersisted(id) ?: continue
                val demote = reason != "profile" &&
                    entry.state == TorrentPolicy.STATE_PROFILE_PAUSED
                if (entry.state != TorrentPolicy.STATE_ACTIVE && !demote) {
                    continue
                }
                entry.state = parked
                persist(entry)
                emit(id, "paused")
            }
        }
        stopSessionIfIdle()
    }

    /**
     * Dart-gated boot/profile-return resume. Only entries
     * persisted active/profile-paused under [profile] revive;
     * returns ids now running for that profile.
     */
    private fun resumePersisted(profile: String): List<String> {
        val running = mutableListOf<String>()
        synchronized(lock) {
            for ((id, job) in jobs) {
                if (job.profile == profile &&
                    job.state == TorrentPolicy.STATE_ACTIVE
                ) {
                    running.add(id)
                }
            }
            val p = prefs()
            val ids = (p.getStringSet("ids", emptySet()) ?: emptySet()).toList()
            for (id in ids) {
                if (jobs.containsKey(id)) continue
                val entry = loadPersisted(id)
                if (entry == null) {
                    unpersist(id)
                    continue
                }
                if (!TorrentPolicy.shouldAutoResume(
                        entry.state, entry.profile, profile,
                        isMetered(), entry.allowMobile,
                    )
                ) {
                    continue
                }
                entry.state = TorrentPolicy.STATE_ACTIVE
                jobs[id] = entry
                persist(entry)
                if (activeCountLocked() >= MAX_ACTIVE) {
                    pending.addLast(id)
                    emit(id, "queued")
                } else {
                    startDownloadLocked(entry)
                }
                running.add(id)
            }
        }
        return running
    }

    private fun startNext() {
        synchronized(lock) {
            while (activeCountLocked() < MAX_ACTIVE && pending.isNotEmpty()) {
                val nextId = pending.removeFirst()
                val job = jobs[nextId] ?: continue
                if (job.state != TorrentPolicy.STATE_ACTIVE) continue
                startDownloadLocked(job)
            }
        }
        maybeStopService()
    }

    /**
     * When nothing is active, stop the session itself: peer
     * connections and the listening socket close, handles are
     * dropped, and a later resume re-adds from persistence.
     */
    private fun stopSessionIfIdle() {
        synchronized(lock) {
            if (jobs.values.any { it.state == TorrentPolicy.STATE_ACTIVE }) return
            val s = session ?: return
            session = null
            for (job in jobs.values) job.handle = null
            try { s.stop() } catch (_: Throwable) {}
        }
        maybeStopService()
    }

    // ── persistence ─────────────────────────────────────────────
    // Each entry: magnet/.torrent uri + folder + profile + state.
    // Removed on any terminal state (done/failed/canceled).
    // Entries written before ronde 58 have no profile/state and
    // therefore never auto-resume; an explicit resume (after
    // Dart's consent check) adopts them.

    private fun prefs() =
        context.getSharedPreferences("torrent_dl", Context.MODE_PRIVATE)

    private fun persist(job: Job) {
        try {
            val obj = JSONObject()
                .put("uri", job.uri)
                .put("tree", job.treeUri ?: JSONObject.NULL)
                .put("mobile", job.allowMobile)
                .put("fileIndex", job.fileIndex ?: JSONObject.NULL)
                .put("episode", job.episode ?: JSONObject.NULL)
                .put("profile", job.profile ?: JSONObject.NULL)
                .put("state", job.state)
            val p = prefs()
            val ids = HashSet(p.getStringSet("ids", emptySet()) ?: emptySet())
            ids.add(job.id)
            p.edit().putString("dl_${job.id}", obj.toString())
                .putStringSet("ids", ids).apply()
        } catch (_: Throwable) {}
    }

    private fun unpersist(id: String) {
        try {
            val p = prefs()
            val ids = HashSet(p.getStringSet("ids", emptySet()) ?: emptySet())
            ids.remove(id)
            p.edit().remove("dl_$id").putStringSet("ids", ids).apply()
        } catch (_: Throwable) {}
    }

    private fun loadPersisted(id: String): Job? {
        return try {
            val raw = prefs().getString("dl_$id", null) ?: return null
            val obj = JSONObject(raw)
            val uri = obj.optString("uri")
            if (uri.isBlank()) return null
            Job(
                id = id,
                uri = uri,
                treeUri = if (obj.isNull("tree")) null else obj.optString("tree"),
                allowMobile = obj.optBoolean("mobile", false),
                fileIndex = if (obj.isNull("fileIndex")) null
                    else obj.optInt("fileIndex"),
                episode = if (obj.isNull("episode")) null
                    else obj.optInt("episode"),
                profile = if (obj.isNull("profile")) null
                    else obj.optString("profile"),
                state = obj.optString("state", TorrentPolicy.STATE_PAUSED),
            )
        } catch (_: Throwable) {
            null
        }
    }

    companion object {
        private const val MAX_ACTIVE = 2
    }
}
