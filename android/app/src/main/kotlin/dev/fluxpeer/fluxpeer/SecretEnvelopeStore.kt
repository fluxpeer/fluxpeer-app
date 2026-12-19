// SPDX-License-Identifier: AGPL-3.0-or-later
package dev.fluxpeer.fluxpeer

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyStore
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import org.json.JSONObject

/**
 * Abstraction over AES-GCM key wrapping (backed by AndroidKeyStore on device and
 * deterministic test ciphers in host JVM unit tests).
 */
internal interface SecretEnvelopeCipher {
    fun encrypt(aad: ByteArray, plaintext: ByteArray): ByteArray
    fun decrypt(aad: ByteArray, ciphertext: ByteArray): ByteArray
}

internal interface KeyValueBacking {
    fun get(key: String): String?
    fun put(key: String, value: String): Boolean
    fun remove(key: String): Boolean
    fun keys(): Set<String>
}

/**
 * Hardware/OS-backed AES-256-GCM cipher stored in AndroidKeyStore.
 * Never exports raw key bytes; binds every ciphertext to its v2 membership key via AAD.
 */
internal class AndroidKeyStoreEnvelopeCipher(
    private val alias: String = "fluxpeer_membership_envelope_v1",
) : SecretEnvelopeCipher {
    private fun getOrCreateKey(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = ks.getKey(alias, null) as? SecretKey
        if (existing != null) return existing
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        val spec = KeyGenParameterSpec.Builder(
            alias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        gen.init(spec)
        return gen.generateKey()
    }

    override fun encrypt(aad: ByteArray, plaintext: ByteArray): ByteArray {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateKey())
        cipher.updateAAD(aad)
        val iv = cipher.iv
        require(iv.size == 12) { "Unexpected GCM IV length: ${iv.size}" }
        val enc = cipher.doFinal(plaintext)
        return ByteArray(1 + iv.size + enc.size).apply {
            this[0] = 1
            System.arraycopy(iv, 0, this, 1, iv.size)
            System.arraycopy(enc, 0, this, 1 + iv.size, enc.size)
        }
    }

    override fun decrypt(aad: ByteArray, ciphertext: ByteArray): ByteArray {
        require(ciphertext.size > 13 && ciphertext[0] == 1.toByte()) { "Unsupported secret envelope" }
        val iv = ciphertext.copyOfRange(1, 13)
        val body = ciphertext.copyOfRange(13, ciphertext.size)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, getOrCreateKey(), GCMParameterSpec(128, iv))
        cipher.updateAAD(aad)
        return cipher.doFinal(body)
    }
}

/**
 * Safe secret-envelope boundary enforcing V14 migration order:
 *   1. Encrypt & write wrapped record under `enc.<v2-key>` (AAD = `<v2-key>`).
 *   2. Read back & decrypt, verifying identity matches `<v2-key>`.
 *   3. Only after verified readback, remove legacy plaintext record.
 * Never deletes the sole legacy record on keystore lock/error and never falls
 * back to writing new secrets into plaintext storage.
 */
internal class SecretEnvelopeStore(
    private val secureBacking: KeyValueBacking,
    private val legacyPlainBacking: KeyValueBacking,
    private val cipher: SecretEnvelopeCipher,
) {
    private val encoder = Base64.getUrlEncoder().withoutPadding()
    private val decoder = Base64.getUrlDecoder()

    fun save(key: String, record: JSONObject) {
        require(key.startsWith("v2.")) { "Complete v2 membership key required" }
        require(Membership.key(record) == key) { "Membership identity mismatch" }
        val wrapped = wrap(key, record.toString())
        val encKey = "enc.$key"
        check(secureBacking.put(encKey, wrapped)) { "Encrypted membership could not be written" }
        // Mandatory readback + identity verification before treating save as durable.
        val verified = loadEncrypted(key)
            ?: throw IllegalStateException("Encrypted membership readback missing")
        check(Membership.key(verified) == key) { "Encrypted readback identity mismatch" }
    }

    fun load(key: String): JSONObject? {
        require(key.startsWith("v2.")) { "Complete v2 membership key required" }
        return loadEncrypted(key)
    }

    /**
     * Migrate a single legacy plaintext entry into encrypted storage.
     * On any failure (keystore locked, write error, readback mismatch), throws
     * and leaves the sole legacy plaintext record untouched.
     */
    fun migrateLegacy(legacyKey: String): String {
        val raw = legacyPlainBacking.get(legacyKey)
            ?: throw IllegalArgumentException("Legacy record not found: $legacyKey")
        val record = JSONObject(raw)
        val v2Key = Membership.key(record)
        save(v2Key, record)
        // Verified readback already succeeded inside save(); safe to remove legacy copy.
        check(legacyPlainBacking.remove(legacyKey)) { "Legacy plaintext cleanup failed" }
        return v2Key
    }

    fun remove(key: String) {
        require(key.startsWith("v2.")) { "Complete v2 membership key required" }
        check(secureBacking.remove("enc.$key")) { "Encrypted membership could not be removed" }
    }

    private fun loadEncrypted(key: String): JSONObject? {
        val encoded = secureBacking.get("enc.$key") ?: return null
        val bytes = decoder.decode(encoded)
        val plain = cipher.decrypt(key.toByteArray(Charsets.UTF_8), bytes)
        val obj = JSONObject(String(plain, Charsets.UTF_8))
        check(Membership.key(obj) == key) { "Stored secret envelope identity mismatch" }
        return obj
    }

    private fun wrap(key: String, plaintext: String): String {
        val ct = cipher.encrypt(key.toByteArray(Charsets.UTF_8), plaintext.toByteArray(Charsets.UTF_8))
        return encoder.encodeToString(ct)
    }
}
