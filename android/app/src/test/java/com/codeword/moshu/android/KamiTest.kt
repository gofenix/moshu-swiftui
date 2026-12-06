package com.codeword.moshu.android

import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale
import kotlin.random.Random
import org.junit.Assert.*
import org.junit.Test

class KamiTest {
    @Test fun indexProducesFourUniqueAnswersAndHonorsRemoval() {
        val target = Word("target", "Cat", "猫；一种动物", pos = " N ")
        val removed = Word("removed", "cats", "小猫", pos = "n")
        val pool = listOf(target, removed, Word("duplicate", "CAT", "猫", pos = "n"),
            Word("bat", "bat", "球棒", pos = " n"), Word("mat", "mat", "垫子", pos = "n"),
            Word("bar", "bar", "酒吧", pos = "n"), Word("cap", "cap", "帽子", pos = "n"),
            Word("run", "run", "跑", pos = "v"))
        val index = WordPoolIndex(pool)
        for (kind in listOf(QuestionKind.Word, QuestionKind.Meaning, QuestionKind.Listening)) {
            val expected = if (kind == QuestionKind.Word) "Cat" else "猫"
            val excluded = if (kind == QuestionKind.Word) "cats" else "小猫"
            val result = index.question(target, kind, retry = true, removed = setOf(removed.id))
            assertTrue(result.retry)
            assertEquals(expected, result.options[result.correctIndex])
            assertEquals(4, result.options.map { it.lowercase(Locale.ROOT) }.toSet().size)
            assertFalse(excluded in result.options)
            assertEquals(result.options.toSet(), index.question(target, kind, removed = setOf(removed.id)).options.toSet())
        }
        assertEquals(emptyList<String>(), index.question(target, QuestionKind.Spelling).options)
        assertEquals(4, question(target, QuestionKind.Word, emptyList()).options.size)
    }

    @Test fun statisticsKeepBookAndGlobalCountsAndExpireAtDueTime() {
        val zone = ZoneId.systemDefault()
        val day = LocalDate.of(2026, 12, 6)
        val now = day.atStartOfDay(zone).toInstant().toEpochMilli()
        val reviews = listOf(
            Review("qwerty_one_now", repetitions = 3, dueAt = now, lastReviewedAt = now, firstReviewedAt = now),
            Review("qwerty_one_later", easiness = 230, repetitions = 2, dueAt = now + 20, lastReviewedAt = now),
            Review("qwerty_one_removed", repetitions = 2, dueAt = now, lastReviewedAt = now, firstReviewedAt = now),
            Review("qwerty_one_unreviewed", dueAt = now),
            Review("qwerty_two_old", dueAt = null, lastReviewedAt = now, firstReviewedAt = now - 1),
        ).associateBy { it.wordId }
        val state = UserState(reviews = reviews, removed = setOf("qwerty_one_removed"))
        val cache = StudyStatisticsCache()
        val stats = cache.get(state, now)
        assertEquals(BookProgress(2, 9, 1, 2, 2), stats.progress("qwerty_one", 10))
        assertEquals(BookProgress(0, 5, 0, 0, 1), stats.progress("qwerty_two", 5))
        assertEquals(3, stats.reviewed)
        assertEquals(1, stats.due)
        assertEquals(1, stats.newToday)
        assertSame(stats, cache.get(state.copy(favorites = setOf("one")), now + 1))
        assertNotSame(stats, cache.get(state.copy(removed = emptySet()), now + 1))
        assertEquals(2, cache.get(state, now + 20).due)
        val tomorrow = day.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
        assertEquals(0, cache.get(state, tomorrow).newToday)
    }

    @Test fun monogramsPreserveCamelCaseAcronymsAndCjk() {
        val cases = mapOf("Python 词汇" to "Py", "C# 词汇" to "C#", "JavaScript" to "JS",
            "GMAT词汇" to "GMAT", "COCA 20000" to "COCA", "TOEIC" to "TOEIC",
            "2025考研英语" to "考", "编程词汇" to "编")
        for ((title, monogram) in cases) assertEquals(title, monogram, bookMonogram(title))
    }

    @Test fun asciiScannerMatchesTokenRegexIncludingApostropheBoundaries() {
        val format = Regex("[A-Za-z]+(?:'[A-Za-z]+)?")
        val cases = listOf("", "can't", "can't'ever", "'end'' start'", "x’yz élan 福aaa9BB", "X-Z", "O'Reilly’s")
        for (text in cases) assertEquals(text, format.findAll(text).count(), countEnglishWords(text))
        val random = Random(6)
        val alphabet = "abYZ' ’*ü文90\n"
        repeat(400) {
            val text = buildString { repeat(random.nextInt(120)) { append(alphabet[random.nextInt(alphabet.length)]) } }
            assertEquals(text, format.findAll(text).count(), countEnglishWords(text))
        }
        val article = Article(title = "A", articleText = "a-b can't", translationText = "", level = "",
            vocabId = "", vocabName = "", wordPool = emptyList(), questions = emptyList())
        assertEquals(3, article.wordCount)
        assertEquals(0, article.copy(articleText = "中文").wordCount)
        assertFalse(json.encodeToString(Article.serializer(), article).contains("wordCount"))
    }
}
