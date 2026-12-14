package com.hutatsu.app

import java.net.URI
import java.security.MessageDigest
import java.net.URLDecoder
import java.net.URLEncoder

/**
 * Pure torrent safety policy (ronde 58 review MEDIUM 5 + HIGH 2).
 *
 * No Android, no libtorrent, no sockets: every decision here is
 * unit-tested on the JVM. The engines call this before any peer,
 * tracker, or metadata contact so an extension/addon-supplied
 * magnet or .torrent URL can never point the device at the LAN,
 * and a persisted download can never auto-resume for the wrong
 * profile or after its consent was revoked.
 */
internal object TorrentPolicy {

    // ── public-host boundary ────────────────────────────────────

    /**
     * Whether [host] is a public internet host: not loopback,
     * LAN, link-local, CGNAT, documentation, multicast/reserved,
     * localhost/mDNS/private-use names, and not an ambiguous
     * numeric spelling resolvers disagree on. Mirrors the Dart
     * public-https boundary.
     */
    fun isPublicHost(rawHost: String?): Boolean {
        if (rawHost.isNullOrEmpty()) return false
        var name = rawHost.lowercase()
        while (name.endsWith(".")) name = name.dropLast(1)
        if (name.isEmpty()) return false
        if (name == "localhost" || name.endsWith(".localhost") ||
            name.endsWith(".local") || name.endsWith(".internal") ||
            name.endsWith(".home.arpa") || name.endsWith(".lan") ||
            name.endsWith(".home") || name.endsWith(".corp") ||
            name.endsWith(".intranet") || name.endsWith(".localdomain") ||
            name.endsWith(".private")
        ) {
            return false
        }
        // Single-label hostname (router, nas): intranet only,
        // never a public host (ronde 58 re-review MEDIUM 5).
        if (!name.contains('.') && !name.contains(':')) return false
        if (name.contains(':')) return !isPrivateIpv6(name)
        val numericish = name.split('.').all {
            it.matches(Regex("^(0x[0-9a-f]+|[0-9]+)$"))
        }
        if (numericish) {
            val quad = parseIpv4(name) ?: return false
            return !isPrivateIpv4(quad)
        }
        return true
    }

    private fun parseIpv4(text: String): IntArray? {
        val parts = text.split('.')
        if (parts.size != 4) return null
        val octets = IntArray(4)
        for ((i, part) in parts.withIndex()) {
            if (part.isEmpty() || part.length > 3) return null
            if (part.length > 1 && part.startsWith("0")) return null
            val value = part.toIntOrNull() ?: return null
            if (value > 255) return null
            octets[i] = value
        }
        return octets
    }

    private fun isPrivateIpv4(o: IntArray): Boolean {
        val a = o[0]
        val b = o[1]
        return a == 0 || a == 10 || a == 127 ||
            (a == 100 && b in 64..127) ||
            (a == 169 && b == 254) ||
            (a == 172 && b in 16..31) ||
            (a == 192 && b == 0) ||
            (a == 192 && b == 168) ||
            (a == 198 && (b == 18 || b == 19)) ||
            (a == 198 && b == 51) ||
            (a == 203 && b == 0) ||
            a >= 224
    }

    private fun isPrivateIpv6(text: String): Boolean {
        var body = text
        var embedded: IntArray? = null
        val lastColon = body.lastIndexOf(':')
        val tail = body.substring(lastColon + 1)
        if (tail.contains('.')) {
            embedded = parseIpv4(tail) ?: return true
            body = body.substring(0, lastColon + 1) + "0:0"
        }
        val halves = body.split("::")
        if (halves.size > 2) return true
        fun parseGroups(part: String): List<Int>? {
            if (part.isEmpty()) return emptyList()
            val groups = mutableListOf<Int>()
            for (piece in part.split(':')) {
                if (piece.isEmpty() || piece.length > 4) return null
                groups.add(piece.toIntOrNull(16) ?: return null)
            }
            return groups
        }
        val head = parseGroups(halves[0]) ?: return true
        val rest = if (halves.size == 2) parseGroups(halves[1]) ?: return true
            else emptyList()
        val groups: List<Int> = if (halves.size == 2) {
            val missing = 8 - head.size - rest.size
            if (missing < 1) return true
            head + List(missing) { 0 } + rest
        } else {
            if (head.size != 8) return true
            head
        }
        if (groups.all { it == 0 }) return true
        if (groups.take(7).all { it == 0 } && groups[7] == 1) return true
        if (groups.take(5).all { it == 0 } &&
            (groups[5] == 0xffff || groups[5] == 0)
        ) {
            val quad = embedded ?: intArrayOf(
                groups[6] shr 8, groups[6] and 0xff,
                groups[7] shr 8, groups[7] and 0xff,
            )
            return isPrivateIpv4(quad)
        }
        // IPv4-translated ::ffff:0:a.b.c.d (RFC 2765 SIIT).
        if (groups.take(4).all { it == 0 } &&
            groups[4] == 0xffff && groups[5] == 0
        ) {
            val quad = embedded ?: intArrayOf(
                groups[6] shr 8, groups[6] and 0xff,
                groups[7] shr 8, groups[7] and 0xff,
            )
            return isPrivateIpv4(quad)
        }
        // NAT64 local-use 64:ff9b:1::/48 is private-use by
        // definition; well-known 64:ff9b::/96 is decided by the
        // embedded IPv4 (64:ff9b::a9fe:a9fe is 169.254.169.254
        // in disguise) (ronde 58 re-review MEDIUM 5).
        if (groups[0] == 0x0064 && groups[1] == 0xff9b && groups[2] == 1) {
            return true
        }
        if (groups[0] == 0x0064 && groups[1] == 0xff9b &&
            groups[2] == 0 && groups[3] == 0 &&
            groups[4] == 0 && groups[5] == 0
        ) {
            val quad = embedded ?: intArrayOf(
                groups[6] shr 8, groups[6] and 0xff,
                groups[7] shr 8, groups[7] and 0xff,
            )
            return isPrivateIpv4(quad)
        }
        val first = groups[0]
        if (first in 0xfe80..0xfebf) return true
        if (first in 0xfec0..0xfeff) return true
        if (first in 0xfc00..0xfdff) return true
        if (first >= 0xff00) return true
        if (first == 0x2001 && groups[1] == 0x0db8) return true
        return false
    }

    /** https, public host, no userinfo, default port only. */
    fun isPublicHttpsUrl(url: String): Boolean {
        val uri = try {
            URI(url)
        } catch (_: Throwable) {
            return false
        }
        if (!uri.scheme.equals("https", ignoreCase = true)) return false
        if (uri.rawUserInfo != null) return false
        if (uri.port != -1 && uri.port != 443) return false
        return isPublicHost(uri.host)
    }

    /**
     * A tracker libtorrent may announce to: known tracker
     * scheme, no userinfo, public host. Non-default ports stay
     * legal; public trackers commonly use them.
     */
    fun isPublicTrackerUrl(value: String): Boolean {
        if (value.length > 512) return false
        val uri = try {
            URI(value)
        } catch (_: Throwable) {
            return false
        }
        val scheme = uri.scheme?.lowercase() ?: return false
        if (scheme !in setOf("http", "https", "udp", "ws", "wss")) return false
        if (uri.rawUserInfo != null) return false
        if (uri.port != -1 && uri.port !in 1..65535) return false
        return isPublicHost(uri.host)
    }

    // ── magnet handling ─────────────────────────────────────────

    private fun magnetParams(uri: String): List<Pair<String, String>> {
        val query = uri.substringAfter('?', "")
        if (query.isEmpty()) return emptyList()
        return query.split('&').mapNotNull { part ->
            val eq = part.indexOf('=')
            if (eq <= 0) return@mapNotNull null
            val key = part.substring(0, eq)
            val value = try {
                URLDecoder.decode(part.substring(eq + 1), "UTF-8")
            } catch (_: Throwable) {
                return@mapNotNull null
            }
            key to value
        }
    }

    /** Normalised lower-case hex info hash from a magnet, or null. */
    fun magnetInfoHashHex(uri: String): String? {
        if (!uri.startsWith("magnet:", ignoreCase = true)) return null
        for ((key, value) in magnetParams(uri)) {
            if (key != "xt") continue
            if (!value.lowercase().startsWith("urn:btih:")) continue
            return normaliseInfoHash(value.substring(9))
        }
        return null
    }

    fun normaliseInfoHash(hash: String): String? {
        val h = hash.trim()
        if (h.matches(Regex("^[a-fA-F0-9]{40}$"))) return h.lowercase()
        if (!h.matches(Regex("^[A-Za-z2-7]{32}$"))) return null
        val alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"
        val bytes = mutableListOf<Int>()
        var buffer = 0
        var bits = 0
        for (ch in h.uppercase()) {
            val value = alphabet.indexOf(ch)
            if (value < 0) return null
            buffer = (buffer shl 5) or value
            bits += 5
            if (bits >= 8) {
                bits -= 8
                bytes.add((buffer shr bits) and 0xff)
            }
        }
        if (bytes.size != 20) return null
        return bytes.joinToString("") { "%02x".format(it) }
    }

    /**
     * Rebuilds a magnet from validated parts only: the btih
     * info hash, public-host trackers (capped), and a numeric
     * file index. Everything else an extension supplied —
     * LAN trackers, `x.pe` direct peer addresses, web seeds,
     * display names — is dropped before libtorrent sees it.
     * Null when there is no usable info hash.
     */
    fun sanitizeMagnet(uri: String): String? {
        val hash = magnetInfoHashHex(uri) ?: return null
        val parts = mutableListOf("xt=urn:btih:$hash")
        var trackers = 0
        var fileIndex: Int? = null
        for ((key, value) in magnetParams(uri)) {
            when (key) {
                "tr" -> if (trackers < 20 && isPublicTrackerUrl(value)) {
                    parts.add("tr=" + URLEncoder.encode(value, "UTF-8"))
                    trackers++
                }
                "so" -> {
                    val parsed = value.toIntOrNull()
                    if (parsed != null && parsed in 0 until 100000) {
                        fileIndex = parsed
                    }
                }
            }
        }
        if (fileIndex != null) parts.add("so=$fileIndex")
        return "magnet:?" + parts.joinToString("&")
    }

    // ── persisted-download resume gate ──────────────────────────

    /** Persisted states for a download entry. */
    const val STATE_ACTIVE = "active"
    const val STATE_PAUSED = "paused"
    const val STATE_PROFILE_PAUSED = "profilePaused"

    /**
     * Whether a persisted entry may auto-resume at boot or on
     * profile return: only when it was mid-flight (active) or
     * parked by a profile switch, belongs to the CURRENT
     * profile, and the metered-network gate allows it. Paused,
     * revoked, legacy (no profile), and other-profile entries
     * never revive on their own. Consent itself is checked in
     * Dart before this is ever reached.
     */
    fun shouldAutoResume(
        state: String?,
        entryProfile: String?,
        activeProfile: String,
        metered: Boolean,
        allowMobile: Boolean,
    ): Boolean {
        if (state != STATE_ACTIVE && state != STATE_PROFILE_PAUSED) {
            return false
        }
        if (entryProfile == null || entryProfile != activeProfile) return false
        if (metered && !allowMobile) return false
        return true
    }

    /**
     * Whether an explicit user resume may run an entry: same
     * profile, or a legacy entry with no profile (adopted by the
     * resuming profile after Dart's consent check).
     */
    fun canManualResume(entryProfile: String?, activeProfile: String): Boolean =
        entryProfile == null || entryProfile == activeProfile

    /**
     * Whether a download start thread may proceed past metadata
     * fetch (ronde 58 review HIGH 3): the job must still be the
     * registered one, its generation must not have been bumped
     * by cancel/pause/revoke/profile-switch, and it must still
     * be active. Anything else aborts before download(), file
     * priorities, resume, or copy.
     */
    fun isStartCurrent(
        registered: Boolean,
        jobGeneration: Int,
        generation: Int,
        state: String,
    ): Boolean = registered && jobGeneration == generation &&
        state == STATE_ACTIVE

    /**
     * A download id as a single safe directory name (ronde 58
     * re-review MEDIUM 6/7). An already-safe id keeps its name
     * (existing downloads keep their directory). Anything else
     * — traversal spellings (".", "..", "...", "../../etc"),
     * separators, empty, over-long — is sanitised AND suffixed
     * with a hash of the full id, so two ids that sanitise to
     * the same string ("a/b" vs "a_b") never share a directory
     * one job could delete under the other, and the result is
     * never "." or ".." (which would make deleteRecursively
     * climb into the parent).
     */
    fun safeDirName(id: String): String {
        val safe = id.length in 1..100 &&
            id.matches(Regex("[A-Za-z0-9._-]+")) &&
            id.any { it != '.' }
        if (safe) return id
        val base = id.replace(Regex("[^A-Za-z0-9._-]"), "_")
            .trim('.')
            .ifEmpty { "_" }
        val clipped = if (base.length > 64) {
            base.take(64).trimEnd('.').ifEmpty { "_" }
        } else {
            base
        }
        val hash = MessageDigest.getInstance("SHA-256")
            .digest(id.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }
            .take(16)
        return "$clipped-$hash"
    }
}
