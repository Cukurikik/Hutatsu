package com.hutatsu.app

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** JUNI-SEC2: the LNReader native fetch must never read a
 * private/loopback/link-local response, redirect hops included. */
class NovelPrivateHostTest {

    @Test
    fun `private and loopback hosts are blocked`() {
        for (host in listOf(
            "127.0.0.1", "10.0.0.5", "192.168.1.10", "172.16.0.1",
            "169.254.169.254", "100.64.0.1", "0.0.0.0", "localhost",
            "nas.local", "router", "printer.lan", "::1",
            "fe80::1", "fd00::1", "::ffff:127.0.0.1", "2130706433",
        )) {
            assertTrue(host, isPrivateHostForNovelFetch(host))
        }
    }

    @Test
    fun `public hosts pass`() {
        for (host in listOf(
            "example.com", "www.webnovel.com", "8.8.8.8",
            "2606:4700:4700::1111",
        )) {
            assertFalse(host, isPrivateHostForNovelFetch(host))
        }
    }
}
