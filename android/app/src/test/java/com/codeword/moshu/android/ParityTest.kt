package com.codeword.moshu.android

import org.junit.Assert.*
import org.junit.Test

class ParityTest {
    private val now = 1_791_000_000_000
    private val words = (0 until 36).map { Word("qwerty_coder_$it", "word$it", "第 $it 个词") }
    private val book = Book("qwerty_coder", "编程词汇", "", words.size, "编程")

    @Test fun sm2FixedIntervalsAndWrongAnswerReset() {
        val first = Review(words.first().id).scheduled(4, now)
        val second = first.scheduled(5, now + 86_400_000)
        val third = second.scheduled(5, now + 7 * 86_400_000)
        val missed = third.scheduled(0, now + 8 * 86_400_000)
        assertEquals(listOf(1, 6, 15, 0), listOf(first.interval, second.interval, third.interval, missed.interval))
        assertEquals("熟悉", third.mastery)
        assertEquals("陌生", missed.mastery)
        assertEquals(now, missed.firstReviewedAt)
    }

    @Test fun queuePrioritizesDueWordsByOriginalVocabId() {
        val due = words[1]
        val other = Word("qwerty_other_a", "other", "跨词书")
        val state = UserState(
            reviews = mapOf(due.id to Review(due.id).scheduled(0, now), other.id to Review(other.id).scheduled(0, now)),
            removed = setOf(words[0].id),
        )
        assertEquals(listOf(due.id, words[2].id), eligible(listOf(other) + words, state, now, 2).map { it.id })
        assertEquals("qwerty_2024hongbao_t1", vocabId("qwerty_2024hongbao_t1_example"))
    }

    @Test fun retryAndBackDoNotScoreTwiceAndQueueRefills() {
        var state = UserState()
        val session = StudySession(words, state, now)
        val first = session.current!!
        val save: (UserState) -> Boolean = { state = it; true }
        assertFalse(session.answer(4, true, state, now) { false })
        assertEquals(first.id, session.current!!.id)
        assertTrue(session.answer(0, true, state, now, save))
        assertTrue(session.wrong)
        session.continueAfterWrong(state, now)
        while (session.current!!.word != first.word) assertTrue(session.answer(4, true, state, now, save))
        assertTrue(session.current!!.retry)
        assertNotEquals(first.kind, session.current!!.kind)
        val before = state
        session.answer(3, true, state, now, save)
        session.back(state, now)
        session.answer(4, false, state, now, save)
        assertEquals(before, state)
        repeat(20) { assertTrue(session.answer(4, true, state, now, save)) }
        assertTrue(state.reviews.size > 16)
    }

    @Test fun readingRotationRetainsDueAndLimitsTargetCount() {
        val due = words.take(2).associate { it.id to Review(it.id).scheduled(0, now) }
        val first = selectReadingWords(words, due, 0, now)
        val second = selectReadingWords(words, due, 1, now)
        assertEquals(6, first.size)
        assertEquals(first.take(2), second.take(2))
        assertNotEquals(first.toSet(), second.toSet())
    }

    @Test fun serializedLearningDataRoundTripsWithoutCredentials() {
        val state = UserState(
            reviews = mapOf(words.first().id to Review(words.first().id).scheduled(5, now)),
            favorites = setOf(words.first().id), preferences = Preferences(spellingEnabled = true),
        )
        val encoded = json.encodeToString(UserState.serializer(), state)
        assertFalse(encoded.contains("apiKey"))
        assertEquals(state, json.decodeFromString(UserState.serializer(), encoded))
    }

    @Test fun endpointOnlyAllowsSecureRemoteAndLocalHttp() {
        assertEquals(
            "http://[::1]:11434/v1/chat/completions",
            endpoint("http://[::1]:11434/v1/", "chat/completions").toString()
        )
        for (url in listOf("http://example.org", "https://key@example.org", "https://example.org?q=secret", "https://example.org#fragment")) {
            assertTrue(runCatching { endpoint(url, "models") }.isFailure)
        }
        assertTrue(isAnthropic("https://api.minimaxi.com/anthropic"))
        assertFalse(isAnthropic("https://api.openai.com/v1"))
    }

    @Test fun readingParserKeepsTextAndOnlyValidFourChoiceQuestions() {
        val content = """{"title":"A short test","article":"A word0, word1, and word2.","translation":"三词。","questions":[{"q":"几个？","options":["三","二","一","四"],"correct":0},{"q":"无效","options":["一"],"correct":0}]}"""
        val result = parseReading(content)
        assertEquals("A short test", result.title)
        assertEquals("三词。", result.translation)
        assertEquals(listOf("三", "二", "一", "四"), result.questions.single().options)
        assertTrue(runCatching { parseReading("  ") }.isFailure)
    }
}
