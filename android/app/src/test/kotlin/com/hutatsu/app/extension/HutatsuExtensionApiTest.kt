package com.hutatsu.app.extension

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class HutatsuExtensionApiTest {
    @Test
    fun `rentang dukungan satu sumber MIN 1 MAX 1`() {
        assertEquals(1, HutatsuExtensionApi.MIN_SUPPORTED_API_VERSION)
        assertEquals(1, HutatsuExtensionApi.MAX_SUPPORTED_API_VERSION)
    }

    @Test
    fun `matriks status versi`() {
        assertEquals(
            ExtensionApiCompatibility.COMPATIBLE,
            HutatsuExtensionApi.evaluate(1).status,
        )
        assertEquals(
            ExtensionApiCompatibility.TOO_OLD,
            HutatsuExtensionApi.evaluate(0).status,
        )
        // Celah MAX lama: SecondaryExtensionClient hanya mengecek MIN,
        // sehingga API 2 lolos dan bisa bind. Harus TOO_NEW.
        assertEquals(
            ExtensionApiCompatibility.TOO_NEW,
            HutatsuExtensionApi.evaluate(2).status,
        )
        assertEquals(
            ExtensionApiCompatibility.INVALID,
            HutatsuExtensionApi.evaluate(null).status,
        )
        assertEquals(
            ExtensionApiCompatibility.INVALID,
            HutatsuExtensionApi.evaluate(-1).status,
        )
    }

    @Test
    fun `hanya compatible yang bisa bind dan punya alasan kosong`() {
        assertTrue(HutatsuExtensionApi.evaluate(1).canBind)
        assertNull(HutatsuExtensionApi.evaluate(1).reason)
        for (v in listOf(0, 2, -1, null)) {
            val verdict = HutatsuExtensionApi.evaluate(v)
            assertFalse("apiVersion=$v", verdict.canBind)
            assertTrue("apiVersion=$v", !verdict.reason.isNullOrBlank())
        }
    }

    @Test
    fun `nama status wire stabil untuk Dart`() {
        assertEquals("compatible", ExtensionApiCompatibility.COMPATIBLE.wireName)
        assertEquals("tooOld", ExtensionApiCompatibility.TOO_OLD.wireName)
        assertEquals("tooNew", ExtensionApiCompatibility.TOO_NEW.wireName)
        assertEquals("invalid", ExtensionApiCompatibility.INVALID.wireName)
    }
}
