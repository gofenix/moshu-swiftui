package com.codeword.moshu.android

import org.junit.Test
import org.junit.Assert.assertEquals
import java.io.File
import java.util.Locale

class KamiBenchmarkTest {
    @Volatile private var sink = 0
    @Test fun bundledWorkloads() {
        val assets = File("../../Core/Sources/MoshuCore/Resources/vocab")
        val words = json.decodeFromString<List<Word>>(assets.resolve("qwerty_coca_20000.json").readText())
        val books = json.decodeFromString<List<Book>>(assets.resolve("_qwerty_index.json").readText())
        assertEquals(43, books.size)
        val now = 1_790_000_000_000L
        val reviews = (0 until 2000).associate { i ->
            val id = "${books[i % books.size].id}_bench$i"
            id to Review(id, repetitions = i % 5, dueAt = now + (i % 3 - 1) * 86_400_000L, lastReviewedAt = now, firstReviewedAt = now)
        }
        val state = UserState(reviews = reviews, removed = reviews.keys.filterIndexed { i, _ -> i % 17 == 0 }.toSet())
        val targets = List(16) { words[(33 + it * 971) % words.size] }
        val article = Article(title = "Benchmark", articleText = ("A careful reader doesn't mistake an ephemeral note for a durable record. " +
            "Clarity comes from reading the whole page and asking what each sentence actually says. ").repeat(10),
            translationText = "", level = "", vocabId = "", vocabName = "", wordPool = emptyList(), questions = emptyList())
        println("KAMI words=${words.size} books=${books.size} reviews=${reviews.size} articleWords=${article.wordCount}")
        measure("questions (warm index)") {
            targets.sumOfIndexed { i, w -> question(w, if (i % 2 == 0) QuestionKind.Meaning else QuestionKind.Word, words).options.size }
        }
        val cache = StudyStatisticsCache()
        fun booksChecksum(stats: StudyStatistics) = books.sumOf { book ->
            val progress = stats.progress(book)
            progress.learned + progress.total + progress.due
        }
        measure("books (warm cache)") { booksChecksum(cache.get(state, now)) }
        measure("books (cold aggregation)") { booksChecksum(StudyStatisticsCache().get(state, now)) }
        measure("questions (cold index)") {
            val index = WordPoolIndex(words)
            targets.sumOfIndexed { i, w -> index.question(w, if (i % 2 == 0) QuestionKind.Meaning else QuestionKind.Word).options.size }
        }
        measure("wordCount") {
            var sum = 0
            repeat(5000) { sum += article.wordCount }
            sum
        }
    }

    private fun measure(name: String, block: () -> Int) {
        repeat(12) { sink = block() }
        val times = LongArray(21) {
            val start = System.nanoTime()
            sink = block()
            System.nanoTime() - start
        }.sorted()
        println(String.format(Locale.ROOT, "KAMI %s median %.6f ms checksum=%d", name, times[times.size / 2] / 1e6, sink))
    }

    private inline fun <T> List<T>.sumOfIndexed(block: (Int, T) -> Int): Int {
        var sum = 0
        forEachIndexed { i, value -> sum += block(i, value) }
        return sum
    }
}
