package com.hutatsu.app

import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import androidx.test.ext.junit.runners.AndroidJUnit4
import java.io.StringReader

@RunWith(AndroidJUnit4::class)
/** Regression checks for authentication nonce binding and newline frame boundaries. */
class CompanionProtocolTest {
    // Shared cross-check vector: test/companion_wire_test.dart pins the same inputs and outputs,
    // so the Kotlin TV/phone and the Dart iPhone/Apple TV compute byte-identical proofs.
    private val nonce = "0123456789abcdef".repeat(4)
    private val tvKey = "04" + "11".repeat(64)
    private val phoneKey = "04" + "22".repeat(64)
    private val clientId = "pairing-vector-client-01"

    /** Pins the version-2 transcript and both proofs to the vector shared with Dart. */
    @Test fun pairingProofMatchesSharedVector() {
        assertEquals(
            "hutatsu-pair-v2|phone|pin|$nonce|$tvKey|$phoneKey|$clientId",
            CompanionReceiver.pairingTranscript("phone", "pin", nonce, tvKey, phoneKey, clientId),
        )
        assertEquals(
            "f2d90e4ff7052077319cc54e45fc434ec907938225c6a358166bc60e58287601",
            CompanionReceiver.pairingProof("123456", "phone", "pin", nonce, tvKey, phoneKey, clientId),
        )
        assertEquals(
            "001bcfca427063ddfd1cd6755ee9a8c1668ad8133df2e092c6bd9f7c7565f25f",
            CompanionReceiver.pairingProof("123456", "tv", "pin", nonce, tvKey, phoneKey, clientId),
        )
        assertEquals(
            "cb82141f16e945209a6f449e23f53f01218cf31cdf2f0191bbd3eebc8b45b0ae",
            CompanionReceiver.pairingProof("tok", "phone", "remembered", nonce, tvKey, "", clientId),
        )
    }

    /** A swapped public key, another nonce, code, client or role all change the proof. */
    @Test fun proofBindsKeysNonceAndRole() {
        val proof = CompanionReceiver.pairingProof("123456", "phone", "pin", nonce, tvKey, phoneKey, clientId)
        val swappedPhone = "04" + "33".repeat(64)
        assertEquals(
            "4b8809ec7fdc00a5f4a8b580bc876b5e9d37bc7ffce4a90aa91ebf21ff8ede27",
            CompanionReceiver.pairingProof("123456", "phone", "pin", nonce, tvKey, swappedPhone, clientId),
        )
        assertFalse(CompanionReceiver.proofMatches(proof,
            CompanionReceiver.pairingProof("123456", "phone", "pin", nonce, tvKey, swappedPhone, clientId)))
        assertFalse(CompanionReceiver.proofMatches(proof,
            CompanionReceiver.pairingProof("123456", "phone", "pin", nonce, swappedPhone, phoneKey, clientId)))
        assertFalse(CompanionReceiver.proofMatches(proof,
            CompanionReceiver.pairingProof("123456", "phone", "pin", "f".repeat(64), tvKey, phoneKey, clientId)))
        assertFalse(CompanionReceiver.proofMatches(proof,
            CompanionReceiver.pairingProof("654321", "phone", "pin", nonce, tvKey, phoneKey, clientId)))
        assertFalse(CompanionReceiver.proofMatches(proof,
            CompanionReceiver.pairingProof("123456", "tv", "pin", nonce, tvKey, phoneKey, clientId)))
        // The old nonce-only proof is not accepted as a version-2 proof.
        assertFalse(CompanionReceiver.proofMatches(proof, CompanionReceiver.proof("123456", nonce)))
        assertTrue(CompanionReceiver.proofMatches(proof, proof))
        assertFalse(CompanionReceiver.proofMatches("abc", "ab"))
        assertEquals(2, CompanionReceiver.pairingVersion)
    }

    /** Ensures consuming one command leaves the next frame available. */
    @Test fun readsOneFrameWithoutConsumingNext() {
        val reader = StringReader("{\"id\":1}\n{\"id\":2}\n").buffered()
        assertEquals(1, CompanionReceiver.readFrame(reader).getInt("id"))
        assertEquals(2, CompanionReceiver.readFrame(reader).getInt("id"))
    }

    /** A frame past the size cap is refused instead of being buffered without limit. */
    @Test(expected = IllegalArgumentException::class)
    fun rejectsOversizedFrame() {
        CompanionReceiver.readFrame(StringReader("x".repeat(262144)).buffered())
    }

    /** A frame that ends without its newline is treated as a dropped connection. */
    @Test(expected = java.io.EOFException::class)
    fun rejectsTruncatedFrame() {
        CompanionReceiver.readFrame(StringReader("{\"id\":1}").buffered())
    }
}
