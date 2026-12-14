package com.hutatsu.app

import java.io.File
import java.net.URL

// Use the requested video, the requested episode's file in a
// batch, or the largest video when neither is supplied.
internal object TorrentFileSelection {
    val VIDEO_EXTENSIONS = listOf(
        ".mp4", ".mkv", ".avi", ".webm", ".mov", ".m4v", ".ts", ".flv",
    )

    private val NON_EPISODE_MARKERS = listOf(
        "sample", "ncop", "nced", "creditless", "trailer", "preview",
        "extras", "extra/", "specials/", "menu", "cm",
    )

    fun select(
        fileCount: Int,
        requestedIndex: Int?,
        sizeAt: (Int) -> Long,
        nameAt: (Int) -> String,
    ): Int = select(fileCount, requestedIndex, null, sizeAt, nameAt)

    fun select(
        fileCount: Int,
        requestedIndex: Int?,
        episode: Int?,
        sizeAt: (Int) -> Long,
        nameAt: (Int) -> String,
    ): Int {
        if (requestedIndex != null) {
            require(requestedIndex in 0 until fileCount) { "bad_file_index" }
            require(isVideo(nameAt(requestedIndex))) { "not_a_video_file" }
            return requestedIndex
        }
        val videos = (0 until fileCount).filter { isVideo(nameAt(it)) && sizeAt(it) > 0 }
        check(videos.isNotEmpty()) { "no_video_in_torrent" }
        if (videos.size == 1) return videos[0]
        if (episode != null && episode > 0) {
            val matches = videos.filter { episodeOf(nameAt(it)) == episode }
            // A batch whose episode file cannot be identified
            // uniquely must fail honestly instead of playing
            // the largest (wrong) episode.
            check(matches.size == 1) { "episode_file_not_found" }
            return matches[0]
        }
        var best = -1
        var bestSize = -1L
        for (i in videos) {
            if (sizeAt(i) > bestSize) {
                best = i
                bestSize = sizeAt(i)
            }
        }
        check(best >= 0) { "no_video_in_torrent" }
        return best
    }

    /**
     * Episode number named by a release file name, or null when
     * no pattern matches unambiguously. Recognises S01E07,
     * E07/EP07/Episode 7, "- 07", "[07]", "07v2" and a leading
     * "07 -". A ".5" special never reads as its whole episode,
     * and sample/NCOP/extras files never read as episodes.
     */
    fun episodeOf(path: String): Int? {
        val lower = path.lowercase().replace('\\', '/')
        val name = lower.substringAfterLast('/')
        if (NON_EPISODE_MARKERS.any { lower.contains(it) }) return null
        val stem = name.substringBeforeLast('.')
        val patterns = listOf(
            Regex("""s\d{1,2}e(\d{1,4})(?!\d)(?!\.\d)"""),
            Regex("""(?:^|[\s._\-\[])(?:ep|episode|e)[\s._-]?(\d{1,4})(?!\d)(?!\.\d)"""),
            Regex("""-\s*(\d{1,4})(?:v\d+)?(?!\.\d)(?=[\s._\-\[(]|$)"""),
            Regex("""\[(\d{1,4})(?:v\d+)?\]"""),
            Regex("""^(\d{1,4})(?:v\d+)?(?!\.\d)[\s._-]"""),
        )
        for (pattern in patterns) {
            val match = pattern.find(stem) ?: continue
            val value = match.groupValues[1].toIntOrNull() ?: continue
            // Resolution/year-looking numbers are not episodes.
            if (value in setOf(360, 480, 540, 720, 1080, 1440, 2160)) continue
            if (value in 1900..2099) continue
            return value
        }
        return null
    }

    private fun isVideo(name: String): Boolean {
        val lower = name.lowercase()
        return VIDEO_EXTENSIONS.any { lower.endsWith(it) }
    }

    /** Resolves [relativePath] inside [root], refusing traversal. */
    fun fileInside(root: File, relativePath: String): File {
        val rootCanonical = root.canonicalFile
        val file = File(rootCanonical, relativePath).canonicalFile
        require(
            file.path == rootCanonical.path ||
                file.path.startsWith(rootCanonical.path + File.separator),
        ) { "path_outside_torrent_dir" }
        return file
    }
}

/**
 * Bounded .torrent metadata fetch (ronde 58 review MEDIUM 5):
 * public-https only on the initial URL AND every redirect hop
 * (redirects are followed manually, at most 3, so a public URL
 * cannot bounce the device onto a LAN service), capped body,
 * one total deadline. The URL is never logged.
 */
internal object TorrentMetadataFetch {
    private const val MAX_BYTES = 10 * 1024 * 1024
    private const val MAX_REDIRECTS = 3
    private const val DEADLINE_MS = 15_000L

    fun fetch(url: String): ByteArray {
        val deadline = System.currentTimeMillis() + DEADLINE_MS
        var current = url
        for (hop in 0..MAX_REDIRECTS) {
            require(TorrentPolicy.isPublicHttpsUrl(current)) {
                "torrent_url_not_public_https"
            }
            val remaining = deadline - System.currentTimeMillis()
            require(remaining > 0) { "torrent_fetch_timeout" }
            val connection = URL(current).openConnection()
                as java.net.HttpURLConnection
            connection.instanceFollowRedirects = false
            connection.connectTimeout = remaining.toInt()
            connection.readTimeout = remaining.toInt()
            connection.setRequestProperty("Accept", "application/x-bittorrent")
            val status = connection.responseCode
            if (status in 300..399) {
                val location = connection.getHeaderField("Location")
                connection.disconnect()
                require(!location.isNullOrBlank() && hop < MAX_REDIRECTS) {
                    "torrent_fetch_redirect"
                }
                // Resolve relative redirects, then loop back to
                // re-validate the hop as public-https.
                current = URL(URL(current), location).toString()
                continue
            }
            require(status in 200..299) { "torrent_fetch_http_$status" }
            connection.inputStream.use { input ->
                val out = java.io.ByteArrayOutputStream()
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    require(System.currentTimeMillis() < deadline) {
                        "torrent_fetch_timeout"
                    }
                    val read = input.read(buffer)
                    if (read < 0) break
                    require(out.size() + read <= MAX_BYTES) {
                        "torrent_file_too_large"
                    }
                    out.write(buffer, 0, read)
                }
                return out.toByteArray()
            }
        }
        throw IllegalStateException("torrent_fetch_redirect")
    }
}
