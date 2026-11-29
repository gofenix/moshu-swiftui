package com.codeword.moshu.android

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.speech.tts.TextToSpeech
import android.util.AtomicFile
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.runInterruptible
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import java.net.HttpURLConnection
import java.security.MessageDigest
import java.util.Locale

class Audio(private val context: Context, private val scope: CoroutineScope) {
    private var pending: Job? = null
    private var player: MediaPlayer? = null
    private var speech: TextToSpeech? = null
    private val speechReady = CompletableDeferred<Boolean>()

    fun speak(text: String, accent: String, system: Boolean = false) {
        stop()
        if (text.isBlank()) return
        pending = scope.launch {
            if (system) {
                speakSystem(text, accent)
                return@launch
            }
            val file = try {
                runInterruptible(Dispatchers.IO) { voiceFile(text, accent) }
            } catch (e: kotlinx.coroutines.CancellationException) {
                throw e
            } catch (_: Exception) {
                speakSystem(text, accent)
                return@launch
            }
            ensureActive()
            val clip = MediaPlayer()
            player = clip
            try {
                clip.setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
                clip.setOnPreparedListener { if (it === player) it.start() }
                clip.setOnCompletionListener { if (it === player) releasePlayer() }
                clip.setOnErrorListener { failed, _, _ ->
                    if (failed === player) {
                        releasePlayer()
                        pending = scope.launch { speakSystem(text, accent) }
                    }
                    true
                }
                clip.setDataSource(file.absolutePath)
                clip.prepareAsync()
            } catch (_: Exception) {
                releasePlayer()
                speakSystem(text, accent)
            }
        }
    }

    fun stop() {
        pending?.cancel()
        pending = null
        releasePlayer()
        speech?.stop()
    }

    fun close() {
        stop()
        speech?.shutdown()
        speech = null
    }

    private fun releasePlayer() {
        val previous = player
        player = null
        previous?.release()
    }

    private suspend fun speakSystem(text: String, accent: String) {
        if (speech == null) speech = TextToSpeech(context) { speechReady.complete(it == TextToSpeech.SUCCESS) }
        if (withTimeoutOrNull(3_000) { speechReady.await() } != true) return
        speech?.apply {
            val preferred = if (accent == "uk") Locale.UK else Locale.US
            if (setLanguage(preferred) < TextToSpeech.LANG_AVAILABLE) setLanguage(Locale.ENGLISH)
            setSpeechRate(0.86f)
            val limit = TextToSpeech.getMaxSpeechInputLength()
            text.chunked(limit).forEachIndexed { index, part ->
                speak(part, if (index == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD, null, "moshu-$index")
            }
        }
    }

    private fun voiceFile(word: String, accent: String): File {
        val hash = MessageDigest.getInstance("SHA-256").digest("$accent:$word".encodeToByteArray())
            .joinToString("") { "%02x".format(it) }
        val location = File(context.cacheDir, "tts/$hash.mp3")
        if (location.isFile && location.length() > 0) return location
        val url = Uri.parse("https://dict.youdao.com/dictvoice").buildUpon()
            .appendQueryParameter("audio", word).appendQueryParameter("type", if (accent == "uk") "1" else "2")
            .build().toString()
        val connection = java.net.URL(url).openConnection() as HttpURLConnection
        val bytes = try {
            connection.instanceFollowRedirects = false
            connection.connectTimeout = 8_000
            connection.readTimeout = 8_000
            check(connection.responseCode == 200 && connection.contentType.orEmpty().contains("audio"))
            connection.inputStream.use { it.readBounded(2_000_000) }.also { check(it.isNotEmpty()) }
        } finally { connection.disconnect() }
        val cache = AtomicFile(location)
        val handle = cache.startWrite()
        try {
            handle.write(bytes)
            cache.finishWrite(handle)
        } catch (e: Exception) {
            cache.failWrite(handle)
            throw e
        }
        return location
    }
}
