package com.auvia.app

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import java.io.File
import java.security.KeyStore
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

object Safe {
    private const val STORE = "AndroidKeyStore"
    private const val ALIAS = "auvia_safe"
    private const val CIPHER = "AES/GCM/NoPadding"
    private const val IV_BYTES = 12
    private const val TAG_BITS = 128
    private const val KEY_FILE = "key"
    private val NAME = Regex("[\\w.@+-]{1,200}")

    private var dataKey: SecretKey? = null

    private fun file(context: Context, name: String): AtomicFile {
        val folder = File(context.noBackupFilesDir, "safe")
        folder.mkdirs()
        return AtomicFile(File(folder, name))
    }

    private fun load(file: AtomicFile): ByteArray? =
        try {
            file.readFully()
        } catch (_: java.io.FileNotFoundException) {
            null
        }

    private fun save(file: AtomicFile, bytes: ByteArray) {
        val stream = file.startWrite()
        try {
            stream.write(bytes)
            file.finishWrite(stream)
        } catch (error: java.io.IOException) {
            file.failWrite(stream)
            throw error
        }
    }

    private fun seal(key: SecretKey, name: String, bytes: ByteArray): ByteArray {
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.ENCRYPT_MODE, key)
        cipher.updateAAD(name.toByteArray())
        return cipher.iv + cipher.doFinal(bytes)
    }

    private fun open(key: SecretKey, name: String, sealed: ByteArray): ByteArray {
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(
            Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_BITS, sealed, 0, IV_BYTES),
        )
        cipher.updateAAD(name.toByteArray())
        return cipher.doFinal(sealed, IV_BYTES, sealed.size - IV_BYTES)
    }

    private fun phoneKey(create: Boolean): SecretKey {
        val store = KeyStore.getInstance(STORE).apply { load(null) }
        (store.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        check(create) { "The phone key is missing" }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, STORE).run {
            init(
                KeyGenParameterSpec.Builder(
                    ALIAS,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
                )
                    .setKeySize(256)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .build()
            )
            generateKey()
        }
    }

    private fun key(context: Context): SecretKey = dataKey ?: run {
        val file = file(context, KEY_FILE)
        if (load(file) == null) {
            val fresh = ByteArray(32).also(SecureRandom()::nextBytes)
            save(file, seal(phoneKey(create = true), KEY_FILE, fresh))
        }
        val bytes = open(phoneKey(create = false), KEY_FILE, load(file)!!)
        SecretKeySpec(bytes, "AES").also { dataKey = it }
    }

    private fun entry(context: Context, name: String): AtomicFile {
        require(NAME.matches(name)) { "Bad name" }
        return file(context, "$name.bin")
    }

    @Synchronized
    fun read(context: Context, name: String): String? {
        val sealed = load(entry(context, name)) ?: return null
        return String(open(key(context), name, sealed))
    }

    @Synchronized
    fun write(context: Context, name: String, text: String?) {
        val file = entry(context, name)
        if (text == null) return file.delete()
        val bytes = text.toByteArray()
        val sealed = seal(key(context), name, bytes)
        check(open(key(context), name, sealed).contentEquals(bytes)) { "Not readable" }
        save(file, sealed)
    }
}
