package com.codeword.moshu.android

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.util.Locale

@Composable
internal fun StatisticsPage(model: MoshuModel) {
    val today = localDay()
    val state = model.state
    val now = System.currentTimeMillis()
    val reviews = state.reviews.values.filter { it.lastReviewedAt != null && it.wordId !in state.removed }
    val current = reviews.filter { vocabId(it.wordId) == state.selectedVocabId }
    val total = ((model.book?.wordCount ?: 0) - state.removed.count { vocabId(it) == state.selectedVocabId }).coerceAtLeast(0)
    val mastered = current.count { it.mastery == "熟悉" || it.mastery == "认识" }
    val learned = current.count { it.repetitions > 0 }
    val due = reviews.count { (it.dueAt ?: Long.MAX_VALUE) <= now }
    val newToday = reviews.count { it.firstReviewedAt?.let(::localDay) == today }
    val minutes = state.studyMinutes.getOrDefault(today.toString(), 0)

    TabPage("图表") {
        Column(Modifier.fillMaxWidth().press { model.selectTab(Tab.Learn) }.padding(vertical = 8.dp)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Metric(due, "待复习", Modifier.weight(1f))
                Metric(newToday, "今日新学", Modifier.weight(1f))
                Metric(minutes, "学习分钟", Modifier.weight(1f))
            }
            Gap(18)
            Row(verticalAlignment = Alignment.CenterVertically) {
                val message = when {
                    reviews.isEmpty() -> "从第一个词开始"
                    due > 0 -> "还有 $due 个词该复习了"
                    else -> "记忆状态很好"
                }
                Ink(message, 14, Modifier.weight(1f), color = paper.muted)
                Glyph("arrow_forward_rounded", 18)
            }
            Gap(18)
            Rule()
        }
        Gap(24)
        Mastery(model, total, listOf(mastered, learned - mastered, current.size - learned, (total - current.size).coerceAtLeast(0)))
        Gap(24)
        Trend(state, today)
        Gap(24)
        Rhythm(state, today)
    }
}

@Composable
private fun Metric(value: Int, label: String, modifier: Modifier) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Ink(value.toString(), 34, color = paper.primary, font = Typeface.English)
        Ink(label, 12, color = paper.muted, font = Typeface.System)
    }
}

@Composable
private fun Mastery(model: MoshuModel, total: Int, counts: List<Int>) {
    val names = listOf("稳固", "学习中", "待巩固", "未学习")
    val colors = listOf(paper.primary, paper.sage, paper.consolidating, paper.divider)
    PaperCard(padding = 16.dp) {
        Column(Modifier.fillMaxWidth().press { model.selectTab(Tab.Books) }) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Section("当前词书掌握")
                    Gap(4)
                    Ink(model.book?.name ?: "暂无词书", 12, color = paper.muted)
                }
                Glyph("chevron_right_rounded", 22, paper.subtle)
            }
            Gap(12)
            Ink(String.format(Locale.ROOT, "%.1f%%", counts.first() * 100.0 / total.coerceAtLeast(1)),
                34, Modifier.testTag("mastery-percentage"), color = paper.primary, font = Typeface.English)
        }
        Gap(16)
        Row(Modifier.fillMaxWidth().height(12.dp).clip(CircleShape).background(paper.divider)) {
            counts.forEachIndexed { index, value ->
                if (value > 0) Box(Modifier.weight(value.toFloat()).fillMaxHeight().background(colors[index]))
            }
        }
        Gap(12)
        listOf(0, 2).forEach { start ->
            Row(Modifier.fillMaxWidth()) {
                for (index in start until start + 2) {
                    Row(Modifier.weight(1f).padding(bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Box(Modifier.padding(top = 4.dp).size(8.dp).clip(CircleShape).background(colors[index]))
                        Column {
                            Ink(names[index], 11, color = paper.muted)
                            Ink(counts[index].toString(), 13, medium = true, font = Typeface.System)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Trend(state: UserState, today: LocalDate) {
    var minutes by rememberSaveable { mutableStateOf(false) }
    var selected by rememberSaveable { mutableIntStateOf(13) }
    val days = List(14) { today.minusDays(13L - it) }
    val source = if (minutes) state.studyMinutes else state.activity
    val values = days.map { source.getOrDefault(it.toString(), 0) }
    val max = values.maxOrNull()?.coerceAtLeast(1) ?: 1
    val day = days[selected]
    val unit = if (minutes) "分钟" else "次"
    PaperCard(padding = 16.dp) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Section("近 14 天", Modifier.weight(1f))
            Row(Modifier.width(132.dp).clip(CircleShape).background(paper.mutedSurface).padding(4.dp)) {
                listOf(false, true).forEach { value ->
                    val active = minutes == value
                    Box(
                        Modifier.weight(1f).heightIn(min = 36.dp).clip(CircleShape)
                            .background(if (active) paper.primary else Color.Transparent).press { minutes = value },
                        contentAlignment = Alignment.Center,
                    ) { Ink(if (value) "时长" else "答题数", 11, color = if (active) paper.paper else paper.muted, medium = true) }
                }
            }
        }
        Gap(4)
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconControl("chevron_left_rounded", "前一天", size = 48.dp, tinted = false, enabled = selected > 0) {
                selected = chartDay(selected, forward = false)
            }
            Ink(day.monthValue.toString() + "月" + day.dayOfMonth + "日 · " + values[selected] + " " + unit,
                12, Modifier.weight(1f).testTag("statistics-selected-day"), color = paper.muted, medium = true, align = TextAlign.Center)
            IconControl("chevron_right_rounded", "后一天", size = 48.dp, tinted = false, enabled = selected < 13) {
                selected = chartDay(selected, forward = true)
            }
        }
        Gap(8)
        Row(
            Modifier.fillMaxWidth().height(128.dp).pointerInput(Unit) {
                detectHorizontalDragGestures { change, _ ->
                    selected = (change.position.x / size.width * 14).toInt().coerceIn(0, 13)
                }
            },
        ) {
            values.forEachIndexed { index, value ->
                Box(
                    Modifier.weight(1f).fillMaxHeight().semantics {
                        contentDescription = days[index].monthValue.toString() + "月" + days[index].dayOfMonth + "日，" + value + unit
                    }.press { selected = index }.padding(horizontal = 2.dp),
                    contentAlignment = Alignment.BottomCenter,
                ) {
                    Box(Modifier.fillMaxWidth().height(if (value == 0) 5.dp else (14 + value * 100 / max).dp)
                        .clip(RoundedCornerShape(3.dp)).background(if (index == selected) paper.primary else paper.sage.copy(alpha = 0.28f)))
                }
            }
        }
        Gap(6)
        Row(Modifier.fillMaxWidth()) {
            days.forEach {
                Ink(it.monthValue.toString() + "/" + it.dayOfMonth, 8, Modifier.weight(1f),
                    color = paper.muted, font = Typeface.System, align = TextAlign.Center, maxLines = 1)
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Rhythm(state: UserState, today: LocalDate) {
    val activity = state.activity
    var active = if (activity.getOrDefault(today.toString(), 0) > 0) today else today.minusDays(1)
    var streak = 0
    while (activity.getOrDefault(active.toString(), 0) > 0) { streak++; active = active.minusDays(1) }
    val first = today.minusDays(84L + today.dayOfWeek.value - 1)
    PaperCard(padding = 16.dp) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Section("90 天学习节奏")
            Ink(today.monthValue.toString() + "月" + today.dayOfMonth + "日止 · " +
                if (streak > 0) "连续 $streak 天" else "今天开始也不晚", 12, color = paper.muted)
        }
        Gap(16)
        BoxWithConstraints(Modifier.fillMaxWidth().testTag("learning-heatmap")) {
            val cell = ((maxWidth - 48.dp) / 13).coerceAtLeast(1.dp)
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                repeat(13) { week ->
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        repeat(7) { day ->
                            val date = first.plusDays((week * 7 + day).toLong())
                            val done = activity.getOrDefault(date.toString(), 0) > 0
                            val tone = if (date > today) Color.Transparent else if (done) paper.sage else paper.mutedSurface
                            Box(Modifier.size(cell).clip(RoundedCornerShape(3.dp)).background(tone)
                                .then(if (date > today) Modifier else Modifier.semantics {
                                    contentDescription = date.monthValue.toString() + "月" + date.dayOfMonth + "日，" +
                                        if (done) "已学习" else "无学习记录"
                                }))
                        }
                    }
                }
            }
        }
        Gap(8)
        Ink("每列一周 · 周一在上，周日在下", 11, color = paper.muted)
    }
}
