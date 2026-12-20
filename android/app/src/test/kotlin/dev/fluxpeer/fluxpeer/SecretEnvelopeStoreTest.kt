// SPDX-License-Identifier: AGPL-3.0-or-later
package dev.fluxpeer.fluxpeer

import java.security.GeneralSecurityException
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.spec.GCMParameterSpec
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], manifest = Config.NONE)
class SecretEnvelopeStoreTest {
    private class MemBacking : KeyValueBacking {
        val map = LinkedHashMap<String, String>()
        override fun get(key: String): String? = map[key]
        override fun put(key: String, value: String): Boolean {
            map[key] = value
            return true
        }
        override fun remove(key: String): Boolean {
            map.remove(key)
            return true
        }
        override fun keys(): Set<String> = map.keys.toSet()
    }

    private class SoftwareAesGcmCipher : SecretEnvelopeCipher {
        var locked = false
        private val key = KeyGenerator.getInstance("AES").apply { init(256) }.generateKey()
        private val rng = SecureRandom()

        override fun encrypt(aad: ByteArray, plaintext: ByteArray): ByteArray {
            if (locked) throw GeneralSecurityException("keystore locked")
            val iv = ByteArray(12).also { rng.nextBytes(it) }
            val c = Cipher.getInstance("AES/GCM/NoPadding")
            c.init(Cipher.ENCRYPT_MODE, key, GCMParameterSpec(128, iv))
            c.updateAAD(aad)
            val enc = c.doFinal(plaintext)
            return ByteArray(1 + iv.size + enc.size).apply {
                this[0] = 1
                System.arraycopy(iv, 0, this, 1, iv.size)
                System.arraycopy(enc, 0, this, 1 + iv.size, enc.size)
            }
        }

        override fun decrypt(aad: ByteArray, ciphertext: ByteArray): ByteArray {
            if (locked) throw GeneralSecurityException("keystore locked")
            val iv = ciphertext.copyOfRange(1, 13)
            val body = ciphertext.copyOfRange(13, ciphertext.size)
            val c = Cipher.getInstance("AES/GCM/NoPadding")
            c.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, iv))
            c.updateAAD(aad)
            return c.doFinal(body)
        }
    }

    private fun record(control: String, net: String, dev: String, secret: String): JSONObject =
        JSONObject(
            mapOf(
                "controlUrl" to control,
                "networkId" to net,
                "deviceId" to dev,
                "client_prikey" to secret,
            ),
        )

    @Test
    fun migrationWritesVerifiedCiphertextBeforeRemovingLegacyAndPreservesOnLock() {
        val secure = MemBacking()
        val legacy = MemBacking()
        val cipher = SoftwareAesGcmCipher()
        val store = SecretEnvelopeStore(secure, legacy, cipher)

        val recA = record("https://a.example", "net-1", "dev-1", "secret-a")
        val recB = record("https://a.example", "net-1", "dev-2", "secret-b")
        legacy.put("net-1-a", recA.toString())

        // 1. Keystore locked -> migration fails, sole legacy record preserved, nothing written to plaintext.
        cipher.locked = true
        try {
            store.migrateLegacy("net-1-a")
            fail("locked keystore must reject migration")
        } catch (_: GeneralSecurityException) {
            // expected
        }
        assertNotNull(legacy.get("net-1-a"))
        assertTrue(secure.keys().isEmpty())

        // 2. Unlocked -> migrates cleanly, verifies readback, removes legacy plaintext, isolates devices.
        cipher.locked = false
        val keyA = store.migrateLegacy("net-1-a")
        assertNull(legacy.get("net-1-a"))
        val rawStored = secure.get("enc.$keyA")!!
        assertTrue("ciphertext must not contain plaintext secret", !rawStored.contains("secret-a"))
        assertEquals("secret-a", store.load(keyA)?.getString("client_prikey"))

        val keyB = Membership.key(recB)
        store.save(keyB, recB)
        assertEquals("secret-b", store.load(keyB)?.getString("client_prikey"))
        assertEquals("secret-a", store.load(keyA)?.getString("client_prikey"))

        // 3. Cross-key ciphertext swap fails AAD authentication.
        secure.put("enc.$keyB", secure.get("enc.$keyA")!!)
        try {
            store.load(keyB)
            fail("cross-device ciphertext swap must fail GCM AAD check")
        } catch (_: GeneralSecurityException) {
            // expected
        }
    }
}
