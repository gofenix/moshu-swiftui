package com.codeword.moshu.android

import androidx.compose.runtime.saveable.SaverScope
import androidx.compose.ui.graphics.toArgb
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.nio.file.Files

class AlignTest {
    private val now = 1_791_000_000_000L
    private val words = (0 until 8).map { Word("qwerty_coder_$it", "word$it", "第 $it 个词") }

    private fun article(text: String = "A short readable article.", questions: List<ReadingQuestion> = listOf(
        ReadingQuestion("几个？", listOf("一", "二", "三", "四"), 0),
    )) = Article(
        title = "Today", articleText = text, translationText = "译文", level = "B1",
        vocabId = "qwerty_coder", vocabName = "编程词汇", wordPool = listOf(words.first()), questions = questions,
    )

    @Test fun corruptDocumentIsQuarantinedAndInvalidStatesAreRejected() {
        val dir = Files.createTempDirectory("moshu-align").toFile()
        try {
            val store = StateStore(dir)
            val raw = "{".toByteArray()
            val document = File(dir, "moshu-android.json")
            document.writeBytes(raw)
            val loaded = store.load()
            assertEquals(UserState(), loaded.state)
            val quarantined = dir.listFiles()!!.single { ".corrupted-" in it.name }
            assertEquals(quarantined.name, loaded.quarantined)
            assertArrayEquals(raw, quarantined.readBytes())
            assertFalse(document.exists())
            val saved = UserState(selectedVocabId = "qwerty_cet4")
            store.save(saved)
            assertEquals(saved, store.load().state)

            val schema = """{"schemaVersion":2}""".toByteArray()
            document.writeBytes(schema)
            val replaced = store.load()
            assertEquals(1, replaced.state.schemaVersion)
            val schemaFile = dir.listFiles()!!.filter { ".corrupted-" in it.name }.maxBy { it.lastModified() }
            assertArrayEquals(schema, schemaFile.readBytes())
            assertFalse(document.exists())

            val invalid = UserState(reviews = mapOf("qwerty_coder_0" to Review("qwerty_coder_0", easiness = 100)))
            document.writeBytes(json.encodeToString(UserState.serializer(), invalid).encodeToByteArray())
            val kept = document.readBytes()
            val rejected = runCatching { store.load() }
            assertTrue(rejected.isFailure)
            assertArrayEquals(kept, document.readBytes())
            assertTrue(runCatching { store.save(invalid) }.isFailure)
            assertArrayEquals(kept, document.readBytes())

            val others = listOf(
                UserState(reviews = mapOf("a" to Review("b"))),
                UserState(reviews = mapOf("a" to Review("a", easiness = 129))),
                UserState(reviews = mapOf("a" to Review("a", easiness = 251))),
                UserState(reviews = mapOf("a" to Review("a", interval = -1))),
                UserState(reviews = mapOf("a" to Review("a", interval = 366))),
                UserState(reviews = mapOf("a" to Review("a", repetitions = -1))),
                UserState(activity = mapOf("2026-01-01" to -1)),
                UserState(studyMinutes = mapOf("2026-01-01" to -1)),
                UserState(openCounts = mapOf("2026-01-01" to -1)),
                UserState(preferences = Preferences(learningMode = "flash")),
                UserState(articles = listOf(article(""))),
                UserState(articles = listOf(article(questions = listOf(ReadingQuestion("q", listOf("只一项"), 0))))),
                UserState(articles = listOf(article(questions = listOf(ReadingQuestion("q", listOf("一", "二", "三", "四"), 4))))),
                UserState(schemaVersion = 2),
            )
            others.forEach { sample ->
                assertTrue(sample.toString(), runCatching { validateUserState(sample) }.isFailure)
                assertTrue(sample.toString(), runCatching { store.save(sample) }.isFailure)
            }
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test fun screenSnapshotRoundTripsArticleComposerAndAiDraft() {
        val memory = ScreenMemory(
            screen = ShownScreen.Article,
            article = article(),
            composerCandidates = words.take(3),
            composerRotation = 2,
            composerSelection = listOf(words[0].id, words[2].id),
            aiBaseURL = "http://127.0.0.1:11434/v1",
            aiModel = "llama3.2",
            aiKeyDraft = "draft-key",
            aiProvider = "Ollama（本地）",
            aiAdvanced = true,
        )
        val scope = object : SaverScope {
            override fun canBeSaved(value: Any) = true
        }
        val saved = with(screenMemorySaver) { with(scope) { save(memory) } }
        assertEquals(saveScreen(memory), saved)
        assertEquals(memory, screenMemorySaver.restore(checkNotNull(saved)))
        assertEquals(memory, restoreScreen(checkNotNull(saved)))
    }

    @Test fun backKeepsRemovedWordAndLoopbackVerifyUsesOllama() {
        var state = UserState()
        val session = StudySession(words, state, now)
        val first = session.current!!
        val save: (UserState) -> Boolean = { state = it; true }
        assertTrue(session.answer(4, true, state, now, save))
        state = state.copy(removed = state.removed + first.word.id)
        session.back(state, now)
        assertEquals(first.word.id, session.current!!.word.id)
        assertTrue(session.current!!.retry)

        assertEquals("ollama", credentialForVerify("http://127.0.0.1:11434/v1", ""))
        assertEquals("ollama", credentialForVerify("http://localhost:11434", "   "))
        assertEquals("", credentialForVerify("https://api.openai.com/v1", ""))
        assertEquals("", credentialForVerify("https://api.openai.com/v1", "   "))
        assertEquals("sk-real", credentialForVerify("https://api.openai.com/v1", " sk-real "))
    }

    @Test fun consolidatingSwatchChartEndsAndReduceMotion() {
        assertEquals(0xFFB9C9DC.toInt(), paperPalette(false).consolidating.toArgb())
        assertEquals(0xFF576B85.toInt(), paperPalette(true).consolidating.toArgb())
        assertEquals(0xFFB9C9DC.toInt(), consolidatingSwatch(false).toArgb())
        assertEquals(0xFF576B85.toInt(), consolidatingSwatch(true).toArgb())
        assertEquals(0, chartDay(0, forward = false))
        assertEquals(1, chartDay(0, forward = true))
        assertEquals(13, chartDay(13, forward = true))
        assertEquals(12, chartDay(13, forward = false))
        val still = studyMotion(reduceMotion = true, revealingWrong = true)
        assertFalse(still.scale)
        assertFalse(still.slide)
        assertTrue(still.commitsAnswer)
        assertFalse(studyMotion(true, revealingWrong = false).slide)
        assertTrue(studyMotion(false, revealingWrong = true).scale)
        assertTrue(studyMotion(false, revealingWrong = false).slide)
        assertTrue(reducesStudyMotion(0f))
        assertFalse(reducesStudyMotion(1f))
    }
}
