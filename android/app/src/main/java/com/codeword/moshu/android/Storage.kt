package com.codeword.moshu.android

import android.content.Context
import android.content.res.AssetManager
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.util.LruCache
import kotlinx.serialization.encodeToString
import java.io.File
import java.io.FileNotFoundException
import java.nio.file.AtomicMoveNotSupportedException
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.security.KeyStore
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class Catalog(private val assets: AssetManager) {
    private val words = LruCache<String, List<Word>>(4)
    private val cues = LruCache<String, Map<String, List<Cue>>>(2)
    val books: List<Book> by lazy { read("vocab/_qwerty_index.json") }

    @Synchronized
    fun words(bookId: String): List<Word> {
        require(books.any { it.id == bookId }) { "词书 ID 无效" }
        return words.get(bookId) ?: read<List<Word>>("vocab/$bookId.json").also { words.put(bookId, it) }
    }

    @Synchronized
    fun example(bookId: String, word: Word): Cue? {
        if (word.exampleEn.isNotBlank()) return Cue(word.exampleEn, word.exampleCn)
        val scope = if (books.any { it.id == vocabId(word.id) }) vocabId(word.id) else bookId
        val entries = cues.get(scope) ?: try {
            read<Map<String, List<Cue>>>("contexts/$scope.json").also { cues.put(scope, it) }
        } catch (_: FileNotFoundException) {
            emptyMap<String, List<Cue>>().also { cues.put(scope, it) }
        }
        return entries[word.id]?.firstOrNull()
    }

    private inline fun <reified T> read(path: String): T =
        assets.open(path).bufferedReader().use { json.decodeFromString(it.readText()) }
}

data class LoadedLearning(val state: UserState, val quarantined: String? = null)

/** Same rejection rules as the Swift `DiskStore.validate`. Schema mismatches are rejected here; load quarantines them instead. */
internal fun validateUserState(s: UserState) {
    require(s.schemaVersion == 1) { "此备份的数据版本高于当前应用，请先升级应用。" }
    for ((key, review) in s.reviews) {
        require(key == review.wordId && review.easiness in 130..250 && review.interval in 0..365 && review.repetitions >= 0) {
            "学习进度包含无效记录，未修改当前数据。"
        }
    }
    for (counts in listOf(s.activity, s.studyMinutes, s.openCounts)) {
        require(counts.values.all { it >= 0 }) { "统计中存在负数，未修改当前数据。" }
    }
    require(s.preferences.learningMode == "quiz" || s.preferences.learningMode == "swipe") { "未知学习模式。" }
    for (article in s.articles) {
        require(article.articleText.isNotEmpty() && article.questions.all { it.options.size == 4 && it.correct in 0..3 }) {
            "阅读内容或题目格式无效，未修改当前数据。"
        }
    }
}

class StateStore(private val directory: File) {
    private val state = File(directory, "moshu-android.json")

    fun load(): LoadedLearning {
        if (!state.exists()) return LoadedLearning(UserState())
        val bytes = state.readBytes()
        val decoded = try {
            json.decodeFromString<UserState>(bytes.decodeToString())
        } catch (_: Exception) {
            return LoadedLearning(UserState(), quarantine(bytes).name)
        }
        if (decoded.schemaVersion != 1) return LoadedLearning(UserState(), quarantine(bytes).name)
        validateUserState(decoded)
        return LoadedLearning(decoded)
    }

    fun save(value: UserState) {
        validateUserState(value)
        check(directory.isDirectory || directory.mkdirs()) { "无法创建学习数据目录" }
        val tmp = File(directory, state.name + ".tmp")
        tmp.writeBytes(json.encodeToString(value).encodeToByteArray())
        try {
            Files.move(tmp.toPath(), state.toPath(), StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
        } catch (_: AtomicMoveNotSupportedException) {
            Files.move(tmp.toPath(), state.toPath(), StandardCopyOption.REPLACE_EXISTING)
        }
    }

    fun backup() {
        if (!state.exists()) return
        val folder = File(directory, "Backups/" + UUID.randomUUID())
        check(folder.mkdirs()) { "无法创建备份目录" }
        state.copyTo(File(folder, state.name))
    }

    /** Moves the original bytes aside. The replacement name matches Swift's `.corrupted-<uuid>` extension. */
    private fun quarantine(bytes: ByteArray): File {
        val dest = File(directory, state.name + ".corrupted-" + UUID.randomUUID())
        if (!state.renameTo(dest)) {
            dest.writeBytes(bytes)
            check(state.delete() || !state.exists()) { "无法隔离损坏数据" }
        }
        return dest
    }
}

/** Endpoint-scoped AES-GCM ciphertext. The encryption key stays in Android Keystore. */
class SecretStore(context: Context) {
    private val prefs = context.getSharedPreferences("moshu-secrets", Context.MODE_PRIVATE)
    private val alias = "com.codeword.moshu.android.reading"

    fun contains(endpoint: String) = prefs.contains(account(endpoint))

    fun get(endpoint: String): String {
        val name = account(endpoint)
        val encoded = prefs.getString(name, null) ?: return ""
        val (iv, encrypted) = encoded.split(':', limit = 2).map { Base64.decode(it, Base64.NO_WRAP) }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, iv))
        cipher.updateAAD(name.encodeToByteArray())
        return cipher.doFinal(encrypted).decodeToString()
    }

    fun put(endpoint: String, secret: String) {
        val name = account(endpoint)
        if (secret.isEmpty()) {
            check(prefs.edit().remove(name).commit())
            return
        }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key())
        cipher.updateAAD(name.encodeToByteArray())
        val encrypted = cipher.doFinal(secret.encodeToByteArray())
        val blob = listOf(cipher.iv, encrypted).joinToString(":") { Base64.encodeToString(it, Base64.NO_WRAP) }
        check(prefs.edit().putString(name, blob).commit())
    }

    fun clear() { check(prefs.edit().clear().commit()) }

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build()
        )
        return generator.generateKey()
    }

    private fun account(endpoint: String) = endpoint.trim().trimEnd('/')
}
