package com.hutatsu.app

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Ronde 58 review fixes: LAN trackers / metadata URLs are refused,
 * magnets are rebuilt from validated parts, and persisted
 * downloads only auto-resume for the same profile from an
 * active/profile-paused state. Fixture hashes only; no network.
 */
class TorrentPolicyTest {
    private val hash = "0123456789abcdef0123456789abcdef01234567"

    @Test
    fun publicHost_rejectsLanLoopbackAndReserved() {
        for (host in listOf(
            "127.0.0.1", "10.0.0.5", "192.168.1.1", "172.16.0.9",
            "169.254.1.1", "100.64.0.1", "0.0.0.0", "224.0.0.1",
            "localhost", "box.local", "svc.internal", "host.home.arpa",
            "::1", "fe80::1", "fd00::1", "::ffff:127.0.0.1",
            "2130706433", "0x7f000001", "0177.0.0.1", "",
        )) {
            assertFalse("host should be refused: $host", TorrentPolicy.isPublicHost(host))
        }
        for (host in listOf(
            "tracker.example.test", "8.8.8.8", "1.1.1.1",
            "2606:4700:4700::1111",
        )) {
            assertTrue("host should be public: $host", TorrentPolicy.isPublicHost(host))
        }
    }

    @Test
    fun publicHttps_requiresHttpsPublicHostNoUserinfoDefaultPort() {
        assertTrue(TorrentPolicy.isPublicHttpsUrl("https://example.test/a.torrent"))
        assertFalse(TorrentPolicy.isPublicHttpsUrl("http://example.test/a.torrent"))
        assertFalse(TorrentPolicy.isPublicHttpsUrl("https://192.168.1.5/a.torrent"))
        assertFalse(TorrentPolicy.isPublicHttpsUrl("https://user:pw@example.test/a.torrent"))
        assertFalse(TorrentPolicy.isPublicHttpsUrl("https://example.test:8443/a.torrent"))
        assertFalse(TorrentPolicy.isPublicHttpsUrl("https://localhost/a.torrent"))
    }

    @Test
    fun trackerUrl_publicHostAnyPortKnownScheme() {
        assertTrue(TorrentPolicy.isPublicTrackerUrl("udp://tracker.example.test:1337/announce"))
        assertTrue(TorrentPolicy.isPublicTrackerUrl("https://tracker.example.test/announce"))
        assertFalse(TorrentPolicy.isPublicTrackerUrl("udp://127.0.0.1:6969/announce"))
        assertFalse(TorrentPolicy.isPublicTrackerUrl("udp://192.168.0.2/announce"))
        assertFalse(TorrentPolicy.isPublicTrackerUrl("ftp://tracker.example.test/x"))
        assertFalse(TorrentPolicy.isPublicTrackerUrl("udp://user@tracker.example.test/x"))
    }

    @Test
    fun sanitizeMagnet_dropsLanTrackersPeersAndWebSeeds() {
        val magnet = "magnet:?xt=urn:btih:$hash" +
            "&tr=" + java.net.URLEncoder.encode("udp://tracker.example.test:1337/announce", "UTF-8") +
            "&tr=" + java.net.URLEncoder.encode("udp://127.0.0.1:6969/announce", "UTF-8") +
            "&tr=" + java.net.URLEncoder.encode("http://192.168.1.9/announce", "UTF-8") +
            "&x.pe=192.168.1.9:6881&ws=https://192.168.1.9/file&dn=Fixture&so=3"
        val clean = TorrentPolicy.sanitizeMagnet(magnet)!!
        assertTrue(clean.contains("xt=urn:btih:$hash"))
        assertTrue(clean.contains("tracker.example.test"))
        assertFalse(clean.contains("127.0.0.1"))
        assertFalse(clean.contains("192.168"))
        assertFalse(clean.contains("x.pe"))
        assertFalse(clean.contains("ws="))
        assertTrue(clean.contains("so=3"))
    }

    @Test
    fun sanitizeMagnet_rejectsMissingOrBadHash() {
        assertNull(TorrentPolicy.sanitizeMagnet("magnet:?dn=Fixture"))
        assertNull(TorrentPolicy.sanitizeMagnet("magnet:?xt=urn:btih:nope"))
        assertNull(TorrentPolicy.sanitizeMagnet("https://example.test/a.torrent"))
    }

    @Test
    fun magnetHash_base32NormalisesToHex() {
        val base32 = "AERUKZ4JVPG66AJDIVTYTK6N54ASGRLH"
        assertEquals(
            hash,
            TorrentPolicy.magnetInfoHashHex("magnet:?xt=urn:btih:$base32"),
        )
    }

    @Test
    fun autoResume_onlyActiveOrProfilePausedSameProfile() {
        assertTrue(TorrentPolicy.shouldAutoResume("active", "a", "a", false, false))
        assertTrue(TorrentPolicy.shouldAutoResume("profilePaused", "a", "a", false, false))
        assertFalse(TorrentPolicy.shouldAutoResume("paused", "a", "a", false, false))
        assertFalse(TorrentPolicy.shouldAutoResume("active", "a", "b", false, false))
        assertFalse(TorrentPolicy.shouldAutoResume("active", null, "a", false, false))
        assertFalse(TorrentPolicy.shouldAutoResume(null, "a", "a", false, false))
        assertFalse(TorrentPolicy.shouldAutoResume("active", "a", "a", true, false))
        assertTrue(TorrentPolicy.shouldAutoResume("active", "a", "a", true, true))
    }

    @Test
    fun manualResume_sameOrLegacyProfileOnly() {
        assertTrue(TorrentPolicy.canManualResume("a", "a"))
        assertTrue(TorrentPolicy.canManualResume(null, "a"))
        assertFalse(TorrentPolicy.canManualResume("a", "b"))
    }

    @Test
    fun startCurrent_cancelPauseRevokeInvalidateStartThread() {
        // Registered, same generation, active: proceed.
        assertTrue(TorrentPolicy.isStartCurrent(true, 3, 3, "active"))
        // Cancel removed the job during metadata fetch.
        assertFalse(TorrentPolicy.isStartCurrent(false, 3, 3, "active"))
        // Pause/revoke/profile-switch bumped the generation.
        assertFalse(TorrentPolicy.isStartCurrent(true, 4, 3, "paused"))
        assertFalse(TorrentPolicy.isStartCurrent(true, 4, 3, "profilePaused"))
        // Parked state never proceeds even at the same generation.
        assertFalse(TorrentPolicy.isStartCurrent(true, 3, 3, "paused"))
    }

    @Test
    fun publicHost_rejectsNonLiteralLanAndNat64() {
        for (host in listOf(
            // Single-label intranet names.
            "router", "nas",
            // Intranet suffixes.
            "nas.lan", "files.home", "tracker.corp", "tracker.intranet",
            "nas.localdomain", "files.private",
            // NAT64 embedding private IPv4 + local-use NAT64.
            "64:ff9b::a9fe:a9fe", "64:ff9b::7f00:1", "64:ff9b:1::1",
            // IPv4-translated loopback.
            "::ffff:0:7f00:1",
        )) {
            assertFalse("host should be refused: $host", TorrentPolicy.isPublicHost(host))
        }
        // NAT64 embedding a public IPv4 stays public.
        assertTrue(TorrentPolicy.isPublicHost("64:ff9b::808:808"))
        assertFalse(TorrentPolicy.isPublicHttpsUrl("https://nas/a.torrent"))
        assertFalse(TorrentPolicy.isPublicHttpsUrl("https://a.lan/a.torrent"))
        assertFalse(
            TorrentPolicy.isPublicHttpsUrl(
                "https://[64:ff9b::a9fe:a9fe]/a.torrent",
            ),
        )
        assertFalse(TorrentPolicy.isPublicTrackerUrl("udp://router/announce"))
        assertFalse(TorrentPolicy.isPublicTrackerUrl("udp://nas.lan/announce"))
    }

    @Test
    fun safeDirName_stripsTraversal() {
        // Sanitised ids carry a hash suffix (see below), so the
        // traversal spelling can never name a parent directory.
        val etc = TorrentPolicy.safeDirName("../../etc")
        assertFalse(etc.contains("/"))
        assertFalse(etc == ".." || etc == ".")
        assertTrue(etc.endsWith("etc") || etc.contains("etc-"))
        val abc = TorrentPolicy.safeDirName("a/b\\c")
        assertFalse(abc.contains("/") || abc.contains("\\"))
        // An already-safe id keeps its directory name.
        assertEquals("a_b_c", TorrentPolicy.safeDirName("a_b_c"))
        assertEquals("dl-123.abc", TorrentPolicy.safeDirName("dl-123.abc"))
    }

    @Test
    fun safeDirName_dotIdsAndCollisionsNeverShareOrClimb() {
        // "." / ".." / "..." must not resolve to the parent.
        for (id in listOf(".", "..", "...", "")) {
            val name = TorrentPolicy.safeDirName(id)
            assertFalse("id '$id' -> '$name'", name == "." || name == "..")
            assertFalse(name.contains("/"))
        }
        // Ids that sanitise alike get different directories, so
        // one job cannot delete another job's saveDir.
        assertFalse(
            TorrentPolicy.safeDirName("a/b") ==
                TorrentPolicy.safeDirName("a_b"),
        )
        assertFalse(
            TorrentPolicy.safeDirName("a/b") ==
                TorrentPolicy.safeDirName("a\\b"),
        )
        assertFalse(
            TorrentPolicy.safeDirName("..") ==
                TorrentPolicy.safeDirName("."),
        )
        // Deterministic: same id, same directory across launches.
        assertEquals(
            TorrentPolicy.safeDirName("a/b"),
            TorrentPolicy.safeDirName("a/b"),
        )
    }
}
