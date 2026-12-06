package com.codeword.moshu.android

import kotlin.math.abs

/** Immutable vocabulary buckets plus a lock-protected scratch row for bounded edit distance. */
internal class WordPoolIndex(pool: List<Word>) {
    private class Entry(val word: Word) {
        val spelling = word.word.lowercase()
        val chars = spelling.toCharArray()
        val compact = word.compact
        val meaning = compact.lowercase()
        val pos = word.pos.trim().lowercase()
        val prefix = chars.firstOrNull()
    }

    private val entries = pool.map(::Entry)
    private val byId = entries.associateBy { it.word.id }
    private val lengths = entries.groupBy { it.chars.size }
    private val prefixes = entries.groupBy { it.prefix }
    private val meaningLengths = entries.groupBy { it.compact.length }
    private val posLengths = entries.groupBy { it.pos to it.compact.length }
    private val row = IntArray((lengths.keys.maxOrNull() ?: 0) + 1)

    @Synchronized
    fun question(word: Word, kind: QuestionKind, retry: Boolean = false, removed: Set<String> = emptySet()): Question {
        if (kind == QuestionKind.Spelling) return Question(word, kind, emptyList(), 0, retry)
        val target = byId[word.id]?.takeIf { it.word === word } ?: Entry(word)
        val spell = kind == QuestionKind.Word
        val correct = if (spell) word.word else target.compact
        val correctKey = if (spell) target.spelling else target.meaning
        val seed = word.id.hashCode()
        val best = arrayOfNulls<Entry>(3)
        val scores = IntArray(3) { Int.MAX_VALUE }

        fun scan(bucket: List<Entry>?) {
            if (bucket.isNullOrEmpty()) return
            var index = seed.mod(bucket.size)
            repeat(minOf(bucket.size, 32)) {
                val other = bucket[index]
                if (++index == bucket.size) index = 0
                val key = if (spell) other.spelling else other.meaning
                if (other.word.id == word.id || other.word.id in removed || key.isEmpty() || key == correctKey) return@repeat
                if (best.any { it != null && (if (spell) it.spelling else it.meaning) == key }) return@repeat
                val score = if (spell) wordScore(target, other, scores[2])
                    else abs(target.compact.length - other.compact.length) + if (target.pos == other.pos) 0 else 80
                if (score >= scores[2]) return@repeat
                var slot = 2
                while (slot > 0 && score < scores[slot - 1]) {
                    best[slot] = best[slot - 1]
                    scores[slot] = scores[slot - 1]
                    slot--
                }
                best[slot] = other
                scores[slot] = score
            }
        }

        if (spell) {
            val n = target.chars.size
            scan(prefixes[target.prefix])
            scan(lengths[n])
            if (best[2] == null) {
                scan(lengths[n - 1])
                scan(lengths[n + 1])
            }
        } else {
            val n = target.compact.length
            scan(posLengths[target.pos to n])
            if (scores[2] > 0) {
                scan(posLengths[target.pos to n - 1])
                scan(posLengths[target.pos to n + 1])
            }
            if (scores[2] > 1) {
                scan(meaningLengths[n])
                scan(meaningLengths[n - 1])
                scan(meaningLengths[n + 1])
            }
        }
        if (best[2] == null) scan(entries)

        val options = ArrayList<String>(4)
        options.add(correct)
        for (entry in best) if (entry != null) options.add(if (spell) entry.word.word else entry.compact)
        if (options.size < 4) {
            for (fallback in if (spell) wordFallbacks else meaningFallbacks) {
                if (options.none { it.equals(fallback, ignoreCase = true) }) options.add(fallback)
                if (options.size == 4) break
            }
        }
        options.shuffle()
        return Question(word, kind, options, options.indexOf(correct), retry)
    }

    private fun wordScore(target: Entry, candidate: Entry, cutoff: Int): Int {
        val a = target.chars
        val b = candidate.chars
        val length = abs(a.size - b.size)
        val prefix = if (target.prefix == candidate.prefix) 3 else 0
        val suffix = if (a.size > 2 && b.size > 2 && a[a.lastIndex] == b[b.lastIndex] &&
            a[a.lastIndex - 1] == b[b.lastIndex - 1]) 2 else 0
        val adjustment = length - prefix - suffix
        if (length * 4 + adjustment >= cutoff) return Int.MAX_VALUE
        // A candidate must beat the third score. Cells outside the corresponding
        // edit-distance band cannot reach an accepted result.
        val limit = if (cutoff == Int.MAX_VALUE) maxOf(a.size, b.size)
            else (cutoff - adjustment - 1) / 4
        val outside = limit + 1
        val initialEnd = minOf(b.size, limit)
        for (j in 0..initialEnd) row[j] = j
        if (initialEnd < b.size) row[initialEnd + 1] = outside
        for (i in 1..a.size) {
            val first = maxOf(1, i - limit)
            val last = minOf(b.size, i + limit)
            var diagonal = row[first - 1]
            row[first - 1] = if (first == 1) i else outside
            var minimum = row[first - 1]
            for (j in first..last) {
                val above = row[j]
                val value = minOf(row[j - 1] + 1, above + 1, diagonal + if (a[i - 1] == b[j - 1]) 0 else 1)
                diagonal = above
                row[j] = value
                minimum = minOf(minimum, value)
            }
            if (minimum > limit) return Int.MAX_VALUE
            if (last < b.size) row[last + 1] = outside
        }
        return row[b.size] * 4 + adjustment
    }

    private companion object {
        val wordFallbacks = listOf("input", "output", "buffer", "module", "runtime")
        val meaningFallbacks = listOf("文件或数据集合", "执行操作的指令", "程序中的输入值", "系统返回的结果", "可复用的代码单元")
    }
}
