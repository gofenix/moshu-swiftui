package com.codeword.moshu.android

import java.time.LocalDate
import java.time.ZoneId

internal data class BookProgress(
    val learned: Int,
    val total: Int,
    val due: Int,
    val mastered: Int,
    val reviewed: Int,
)

internal class StudyStatistics(state: UserState, now: Long, today: LocalDate, zone: ZoneId) {
    private class Counts {
        var learned = 0
        var removed = 0
        var due = 0
        var mastered = 0
        var reviewed = 0
    }

    private val books = HashMap<String, Counts>()
    var due = 0; private set
    var newToday = 0; private set
    var reviewed = 0; private set
    var nextDue = Long.MAX_VALUE; private set

    init {
        val dayStart = today.atStartOfDay(zone).toInstant().toEpochMilli()
        val dayEnd = today.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
        for (id in state.removed) books.getOrPut(vocabId(id), ::Counts).removed++
        for (review in state.reviews.values) {
            if (review.lastReviewedAt == null || review.wordId in state.removed) continue
            val counts = books.getOrPut(vocabId(review.wordId), ::Counts)
            reviewed++
            counts.reviewed++
            if (review.repetitions > 0) counts.learned++
            if (review.repetitions >= 2 && review.easiness >= 230) counts.mastered++
            val date = review.dueAt
            if (date != null) {
                if (date <= now) {
                    due++
                    counts.due++
                } else if (date < nextDue) nextDue = date
            }
            val first = review.firstReviewedAt
            if (first != null && first >= dayStart && first < dayEnd) newToday++
        }
    }

    fun progress(book: Book) = progress(book.id, book.wordCount)

    fun progress(id: String, total: Int): BookProgress {
        val counts = books[id]
        return BookProgress(
            counts?.learned ?: 0, (total - (counts?.removed ?: 0)).coerceAtLeast(0),
            counts?.due ?: 0, counts?.mastered ?: 0, counts?.reviewed ?: 0,
        )
    }
}

/** Snapshot identity is stable across unrelated state changes. Invalidate at midnight or the next due instant. */
internal class StudyStatisticsCache {
    private var reviews: Map<String, Review>? = null
    private var removed: Set<String>? = null
    private var zone: ZoneId? = null
    private var validFrom = Long.MIN_VALUE
    private var validUntil = Long.MIN_VALUE
    private var snapshot: StudyStatistics? = null

    fun get(state: UserState, now: Long): StudyStatistics {
        val currentZone = ZoneId.systemDefault()
        val previous = snapshot
        if (previous != null && state.reviews === reviews && state.removed === removed && zone == currentZone &&
            now >= validFrom && now < validUntil) return previous

        val today = java.time.Instant.ofEpochMilli(now).atZone(currentZone).toLocalDate()
        return StudyStatistics(state, now, today, currentZone).also {
            reviews = state.reviews
            removed = state.removed
            zone = currentZone
            validFrom = now
            validUntil = minOf(today.plusDays(1).atStartOfDay(currentZone).toInstant().toEpochMilli(), it.nextDue)
            snapshot = it
        }
    }
}
