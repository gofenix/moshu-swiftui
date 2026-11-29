package com.codeword.moshu.android

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.random.Random

@Serializable
data class Book(val id: String, val name: String, val description: String, val wordCount: Int, val category: String)

@Serializable
data class Word(
    val id: String,
    val word: String,
    val translation: String,
    val phonetic: String = "",
    val translations: List<String> = emptyList(),
    val pos: String = "",
    val exampleEn: String = "",
    val exampleCn: String = "",
    val level: String = "",
    val domain: String = "",
    val synonyms: List<String> = emptyList(),
    val antonyms: List<String> = emptyList(),
) {
    val compact by lazy(LazyThreadSafetyMode.PUBLICATION) { compactMeaning(translation) }
}

@Serializable
data class Cue(val text: String, val translation: String)

@Serializable
data class Review(
    val wordId: String,
    val easiness: Int = 250,
    val interval: Int = 0,
    val repetitions: Int = 0,
    val dueAt: Long? = null,
    val lastReviewedAt: Long? = null,
    val firstReviewedAt: Long? = null,
) {
    fun scheduled(quality: Int, now: Long): Review {
        require(quality in 0..5)
        val diff = (5 - quality).toDouble()
        val ease = ((easiness / 100.0 + 0.1 - diff * (0.08 + diff * 0.02)).coerceIn(1.3, 2.5) * 100).roundToInt()
        val repeats = if (quality < 3) 0 else repetitions + 1
        val days = when (repeats) {
            0 -> 0
            1 -> 1
            2 -> 6
            else -> (interval * ease / 100.0).roundToInt().coerceIn(1, 365)
        }
        return copy(
            easiness = ease, interval = days, repetitions = repeats,
            dueAt = now + days * 86_400_000L, lastReviewedAt = now, firstReviewedAt = firstReviewedAt ?: now,
        )
    }

    val mastery: String get() = when {
        lastReviewedAt == null -> "待学习"
        repetitions == 0 -> "陌生"
        easiness >= 250 && repetitions >= 3 -> "熟悉"
        easiness >= 230 && repetitions >= 2 -> "认识"
        else -> "模糊"
    }
}

@Serializable
data class Preferences(
    val spellingEnabled: Boolean = false,
    val listeningEnabled: Boolean = false,
    val learningMode: String = "quiz",
) {
    val cards get() = learningMode == "swipe"
    val kinds get() = if (cards) listOf(QuestionKind.Spelling) else buildList {
        add(QuestionKind.Meaning)
        add(QuestionKind.Word)
        if (listeningEnabled) add(QuestionKind.Listening)
        if (spellingEnabled) add(QuestionKind.Spelling)
    }
}

@Serializable
data class AiSettings(
    val baseURL: String = "https://api.minimaxi.com/anthropic",
    val model: String = "MiniMax-M2.7",
) {
    val local get() = isLoopback(runCatching { java.net.URI(baseURL).host }.getOrNull())
}

@Serializable
data class ReadingQuestion(val q: String, val options: List<String>, val correct: Int)

@Serializable
data class Article(
    val id: String = UUID.randomUUID().toString(),
    val createdAt: Long = System.currentTimeMillis(),
    val title: String,
    val articleText: String,
    val translationText: String,
    val level: String,
    val vocabId: String,
    val vocabName: String,
    val wordPool: List<Word>,
    val questions: List<ReadingQuestion>,
) {
    val displayTitle: String get() = title.trim().ifEmpty {
        articleText.split('.', '!', '?', '\n').firstOrNull { it.isNotBlank() }
            ?.trim()?.split(Regex("\\s+"))?.take(7)?.joinToString(" ")?.let {
                if (it.length > 52) it.take(51) + "…" else it
            } ?: "Today in Code"
    }
    val wordCount get() = englishToken.findAll(articleText).count()
}

@Serializable
data class UserState(
    val schemaVersion: Int = 1,
    val reviews: Map<String, Review> = emptyMap(),
    val activity: Map<String, Int> = emptyMap(),
    val favorites: Set<String> = emptySet(),
    val removed: Set<String> = emptySet(),
    val openCounts: Map<String, Int> = emptyMap(),
    val studyMinutes: Map<String, Int> = emptyMap(),
    val selectedVocabId: String = "qwerty_coder",
    val preferences: Preferences = Preferences(),
    val ai: AiSettings = AiSettings(),
    val accent: String = "us",
    val articles: List<Article> = emptyList(),
)

internal val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
internal val englishToken = Regex("[A-Za-z]+(?:'[A-Za-z]+)?")
fun localDay(whenMs: Long = System.currentTimeMillis()): LocalDate =
    Instant.ofEpochMilli(whenMs).atZone(ZoneId.systemDefault()).toLocalDate()

enum class QuestionKind { Meaning, Word, Listening, Spelling }

data class Question(
    val word: Word,
    val kind: QuestionKind,
    val options: List<String>,
    val correctIndex: Int,
    val retry: Boolean = false,
    val id: UUID = UUID.randomUUID(),
)

fun vocabId(wordId: String): String =
    if (wordId.startsWith("qwerty_") && wordId.count { it == '_' } >= 2) wordId.substringBeforeLast('_') else wordId

fun eligible(words: List<Word>, state: UserState, now: Long, limit: Int): List<Word> {
    val available = words.asSequence().filterNot { it.id in state.removed }
    val due = available.filter {
        vocabId(it.id) == state.selectedVocabId && (state.reviews[it.id]?.dueAt ?: Long.MAX_VALUE) <= now
    }.sortedBy { state.reviews[it.id]?.dueAt }
    val new = available.filter { it.id !in state.reviews }
    return (due + new).take(limit).toList()
}

fun question(word: Word, kind: QuestionKind, pool: List<Word>, retry: Boolean = false): Question {
    if (kind == QuestionKind.Spelling) return Question(word, kind, emptyList(), 0, retry)
    val spell = kind == QuestionKind.Word
    val correct = if (spell) word.word else word.compact
    val seen = mutableSetOf(correct.lowercase())
    val best = mutableListOf<Pair<String, Int>>()
    val pos = word.pos.trim().lowercase()
    for (other in pool) {
        if (other.id == word.id) continue
        val value = if (spell) other.word else other.compact
        val normalized = value.lowercase()
        if (value.isEmpty() || normalized in seen) continue
        if (spell && best.size == 3 && abs(word.word.length - value.length) * 5 - 5 >= best.last().second) continue
        val score = if (spell) wordScore(word.word, value) else {
            val partPenalty = if (pos == other.pos.trim().lowercase()) 0 else 80
            partPenalty + abs(correct.length - value.length)
        }
        if (best.size < 3 || score < best.last().second) {
            best.add(value to score)
            best.sortBy { it.second }
            if (best.size > 3) seen.remove(best.removeAt(best.lastIndex).first.lowercase())
            seen.add(normalized)
        }
    }
    val fallbacks = if (spell) listOf("input", "output", "buffer", "module", "runtime")
        else listOf("文件或数据集合", "执行操作的指令", "程序中的输入值", "系统返回的结果", "可复用的代码单元")
    val options = (listOf(correct) + best.map { it.first } + fallbacks.filter { seen.add(it.lowercase()) })
        .take(4).shuffled()
    return Question(word, kind, options, options.indexOf(correct), retry)
}

fun compactMeaning(raw: String): String {
    val base = raw.substringBefore('【').trim().ifEmpty { raw.trim() }
    val first = base.split(';', '；').firstOrNull { it.isNotBlank() }?.trim() ?: base
    return if (first.length > 48) first.take(47) + "…" else first
}

fun displayMeaning(raw: String): String = cjkPunctuation(raw)
    .replace(Regex(" (adj|adv|n|v|vt|vi|prep|conj|pron|num|art|aux|int)\\."), "\n$1.")
    .lineSequence().map { it.trim() }.filter { it.isNotEmpty() }.joinToString("\n")

fun cjkPunctuation(raw: String): String {
    val text = raw.trim()
    return buildString {
        var skipSpace = false
        for ((index, char) in text.withIndex()) {
            if (skipSpace && char == ' ') { skipSpace = false; continue }
            skipSpace = false
            val before = text.getOrNull(index - 1) ?: ' '
            val after = text.getOrNull(index + 1) ?: ' '
            if ((char == ',' || char == ';') && (before in '\u4e00'..'\u9fff' || after in '\u4e00'..'\u9fff')) {
                append(if (char == ',') '，' else '；')
                skipSpace = true
            } else append(char)
        }
    }
}

private fun wordScore(target: String, candidate: String): Int {
    val a = target.lowercase()
    val b = candidate.lowercase()
    val prefix = if (a.firstOrNull() == b.firstOrNull()) -3 else 0
    val suffix = if (a.length > 2 && b.length > 2 && a.endsWith(b.takeLast(2))) -2 else 0
    var previous = IntArray(b.length + 1) { it }
    var current = IntArray(b.length + 1)
    for (i in a.indices) {
        current[0] = i + 1
        for (j in b.indices) current[j + 1] = minOf(
            current[j] + 1, previous[j + 1] + 1, previous[j] + if (a[i] == b[j]) 0 else 1,
        )
        val row = previous
        previous = current
        current = row
    }
    return previous.last() * 4 + abs(a.length - b.length) + prefix + suffix
}

/** Loopback verify uses the same non-empty placeholder as the Swift client. Remote calls keep the trimmed user key. */
internal fun credentialForVerify(baseURL: String, key: String): String =
    if (AiSettings(baseURL, "").local) "ollama" else key.trim()

/** 14-day chart index. Moving past either end leaves the selection where it is. */
internal fun chartDay(selected: Int, forward: Boolean): Int {
    val next = if (forward) selected + 1 else selected - 1
    return if (next in 0..13) next else selected
}

/** Study page changes. Reduce motion drops scale and slide; the answer still commits. */
internal data class StudyMotion(val scale: Boolean, val slide: Boolean, val commitsAnswer: Boolean = true)

internal fun reducesStudyMotion(animatorDurationScale: Float) = animatorDurationScale == 0f

internal fun studyMotion(reduceMotion: Boolean, revealingWrong: Boolean) = StudyMotion(
    scale = !reduceMotion && revealingWrong,
    slide = !reduceMotion && !revealingWrong,
)

fun swipeQuality(ms: Long, review: Review?): Int = when {
    ms < 3_000 && review != null && (review.repetitions >= 2 || review.easiness >= 230) -> 5
    ms < 8_000 -> 4
    ms < 18_000 -> 3
    else -> 0
}

fun selectReadingWords(words: List<Word>, reviews: Map<String, Review>, rotation: Int, now: Long): List<Word> {
    val (due, other) = words.partition { (reviews[it.id]?.dueAt ?: Long.MAX_VALUE) <= now }
    val count = minOf(words.size, due.size.coerceIn(6, 10))
    if (words.size <= count) return words
    if (due.size >= count) return due.take(count)
    return due + List(count - due.size) { other[(rotation + it).mod(other.size)] }
}

/** A tab's queue survives navigation. The owner publishes a new revision after a mutation. */
class StudySession(private val pool: List<Word>, state: UserState, now: Long) {
    private val questions = mutableListOf<Question>()
    private val history = ArrayDeque<Question>()
    private val scored = mutableSetOf<String>()
    private val queued = mutableSetOf<String>()
    private var serial = 0
    private var mode = state.preferences.learningMode
    private var lastInteraction: Long? = null
    private var activeSeconds = 0
    var index: Int = 0; private set
    var wrong: Boolean = false; private set
    var startedAt: Long = now; private set
    val size get() = questions.size
    val current get() = questions.getOrNull(index)
    val previous get() = history.lastOrNull()?.word
    val next get() = questions.getOrNull(index + 1)?.word

    init { refill(state, now) }

    private fun refill(state: UserState, now: Long) {
        if (size - index > 5) return
        val remaining = pool.filter { it.id !in queued && it.id !in scored }
        val allowed = pool.filterNot { it.id in state.removed }
        val kinds = state.preferences.kinds
        eligible(remaining, state, now, 16 - (size - index)).forEach { word ->
            questions.add(question(word, kinds[serial++ % kinds.size], allowed))
            queued.add(word.id)
        }
    }

    fun preferencesChanged(state: UserState, now: Long) {
        val fromCards = mode == "swipe"
        mode = state.preferences.learningMode
        if (state.preferences.cards) return
        val allowed = pool.filterNot { it.id in state.removed }
        val kinds = state.preferences.kinds
        for (i in index until size) {
            if (i == index && (!fromCards || wrong)) continue
            val old = questions[i]
            questions[i] = question(old.word, kinds[serial++ % kinds.size], allowed, old.retry)
        }
        if (fromCards) startedAt = now
    }

    fun answer(
        quality: Int, objective: Boolean, state: UserState, now: Long,
        save: (UserState) -> Boolean,
    ): Boolean {
        val q = current ?: return false
        if (wrong) return false
        val seconds = activeSeconds + (lastInteraction?.let { ((now - it) / 1000).toInt().coerceIn(1, 60) } ?: 0)
        var latest = state
        if (!q.retry && q.word.id !in scored) {
            val day = localDay(now).toString()
            latest = state.copy(
                reviews = state.reviews + (q.word.id to (state.reviews[q.word.id] ?: Review(q.word.id)).scheduled(quality, now)),
                activity = state.activity + (day to (state.activity.getOrDefault(day, 0) + 1)),
                studyMinutes = state.studyMinutes + (day to (state.studyMinutes.getOrDefault(day, 0) + seconds / 60)),
            )
            if (!save(latest)) return false
            scored.add(q.word.id)
            activeSeconds = seconds % 60
        }
        lastInteraction = now
        if (objective && quality < 3) wrong = true else advance(latest, now)
        return true
    }

    fun continueAfterWrong(state: UserState, now: Long, skip: Boolean = false) {
        val q = current ?: return
        if (!wrong) return
        if (!skip) {
            val kind = state.preferences.kinds.firstOrNull { it != q.kind } ?: QuestionKind.Spelling
            val retry = question(q.word, kind, pool.filterNot { it.id in state.removed }, retry = true)
            questions.add((index + Random.nextInt(4, 7)).coerceAtMost(size), retry)
        }
        advance(state, now)
    }

    fun back(state: UserState, now: Long) {
        if (wrong) return
        val prior = history.removeLastOrNull() ?: return
        questions.add(index, question(prior.word, prior.kind, pool.filterNot { it.id in state.removed }, retry = true))
        reset(now)
    }

    fun removed(state: UserState, now: Long) {
        val before = current?.id
        questions.subList(index, size).removeAll { it.word.id in state.removed }
        refill(state, now)
        if (before != current?.id) reset(now)
    }

    private fun advance(state: UserState, now: Long) {
        current?.let(history::addLast)
        if (history.size > 64) history.removeFirst()
        index++
        if (index > 64) {
            questions.subList(0, index).clear()
            index = 0
        }
        refill(state, now)
        reset(now)
    }

    private fun reset(now: Long) {
        wrong = false
        startedAt = now
    }
}
