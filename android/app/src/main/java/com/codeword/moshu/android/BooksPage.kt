package com.codeword.moshu.android

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

private val categories = listOf("编程", "考试英语", "青少年英语", "综合")

@Composable
internal fun BooksPage(model: MoshuModel) {
    val statistics = model.statistics()
    var search by rememberSaveable { mutableStateOf("") }
    var category by rememberSaveable { mutableStateOf("全部") }
    val filtered = remember(search, category, model.books) {
        val query = search.trim()
        model.books.filter {
            (category == "全部" || it.category == category) &&
                (it.name + it.category + it.description).contains(query, ignoreCase = true)
        }.groupBy { it.category }
    }
    TabPage("词书") {
        Section("当前词书")
        model.book?.let { selected ->
            Gap(16)
            val p = statistics.progress(selected)
            PaperCard(Modifier.press(!model.loading) { model.selectBook(selected) }, 16.dp, 12.dp) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    BookCover(selected, 48.dp, 58.dp, 23)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Ink(selected.name, 20, maxLines = 1)
                        if (selected.description.isNotBlank() && selected.description != selected.name) {
                            Ink(selected.description, 12, color = paper.muted, maxLines = 1)
                        }
                        Ink("当前词书 · 已学 " + p.learned + " / " + p.total, 12, color = paper.muted)
                    }
                    Glyph("arrow_forward_rounded", 22)
                }
                Box(
                    Modifier.fillMaxWidth().height(6.dp).clip(RoundedCornerShape(4.dp)).background(paper.mutedSurface),
                ) {
                    Box(Modifier.fillMaxWidth((p.learned.toFloat() / p.total.coerceAtLeast(1)).coerceIn(0f, 1f))
                        .fillMaxHeight().background(paper.primary))
                }
            }
        }

        Gap(24)
        PaperInput(
            search, { search = it }, "搜索词书或分类", Modifier.testTag("book-search"),
            keyboard = KeyboardOptions(autoCorrectEnabled = false), leading = "search_rounded",
            trailing = if (search.isEmpty()) null else ({
                IconControl("close_rounded", "清空搜索", tinted = false) { search = "" }
            }),
        )
        Gap(12)
        Row(
            Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            (listOf("全部") + categories).forEach { name ->
                val chosen = category == name
                val shape = CircleShape
                Box(
                    Modifier.heightIn(min = 44.dp).clip(shape).background(if (chosen) paper.surface else paper.surface.copy(alpha = 0.6f))
                        .border(if (chosen) 1.dp else 0.5.dp, if (chosen) paper.primary else paper.divider, shape)
                        .semantics { selected = chosen }.testTag("category-$name").press { category = name }
                        .padding(horizontal = 10.dp, vertical = 6.dp),
                    contentAlignment = Alignment.Center,
                ) { Ink(name, 12, color = if (chosen) paper.primary else paper.muted, medium = true) }
            }
        }
        if (filtered.isEmpty()) EmptyHint("search_off_outlined", "没有找到相关词书", Modifier.padding(top = 20.dp))
        val sorted = categories.filter { it in filtered } + filtered.keys.filterNot(categories::contains)
        sorted.forEach { name ->
            val group = filtered.getValue(name)
            Gap(20)
            Section(name + " · " + group.size)
            Gap(8)
            PaperCard(padding = 0.dp) {
                group.forEachIndexed { index, book ->
                    BookRow(model, book, statistics.progress(book))
                    if (index < group.lastIndex) Rule(Modifier.padding(horizontal = 16.dp))
                }
            }
        }
    }
}

@Composable
private fun BookRow(model: MoshuModel, book: Book, p: BookProgress) {
    val current = model.book?.id == book.id
    Row(
        Modifier.fillMaxWidth().testTag("book-" + book.id).press(!model.loading) { model.selectBook(book) }
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        BookCover(book, 38.dp, 46.dp, 18)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Ink(book.name, 16, Modifier.weight(1f, fill = false), color = if (current) paper.primary else paper.ink, maxLines = 1)
                if (current) SoftTag("当前")
            }
            val prefix = if (p.due > 0) "待复习 " + p.due + " · " else ""
            Ink(prefix + "已学 " + p.learned + " / " + p.total, 11, color = paper.muted, maxLines = 1)
        }
        Glyph("chevron_right_rounded", 22, paper.subtle)
    }
}

@Composable
private fun BookCover(book: Book, width: Dp, height: Dp, textSize: Int) {
    val shape = RoundedCornerShape(3.dp)
    Box(
        Modifier.size(width, height)
            .shadow(2.dp, shape, ambientColor = Color(0x121C1B18), spotColor = Color(0x121C1B18))
            .clip(shape).background(paper.mutedSurface).border(0.5.dp, paper.hairline, shape),
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.align(Alignment.CenterStart).width(3.5.dp).fillMaxHeight().background(paper.primary))
        Box(Modifier.align(Alignment.CenterStart).offset(x = 3.5.dp).width(0.5.dp).fillMaxHeight().background(paper.hairline))
        Box(Modifier.align(Alignment.CenterEnd).width(1.dp).fillMaxHeight().background(paper.surface))
        val monogram = remember(book.name) { bookMonogram(book.name) }
        val typeSize = if (monogram.length <= 2) textSize else textSize * 2 / monogram.length
        Ink(monogram, typeSize, Modifier.padding(start = 3.5.dp), color = paper.ink, medium = true, maxLines = 1)
    }
}

private val latinMonogramToken = Regex("[A-Za-z]+(?:[#+]+)?")

internal fun bookMonogram(name: String): String {
    val title = name.trimStart().dropWhile { it.isDigit() || it.isWhitespace() || it == '-' || it == '·' }
    val first = title.firstOrNull() ?: return name.trim().take(1)
    if (first !in 'A'..'Z' && first !in 'a'..'z') return String(Character.toChars(title.codePointAt(0)))
    val token = latinMonogramToken.find(title)?.value ?: return first.toString()
    if (token.any { it == '#' || it == '+' } || token.length <= 2 || token.length <= 6 && token.all { it in 'A'..'Z' }) {
        return token
    }
    val capitals = token.filter { it in 'A'..'Z' }
    return if (capitals.length in 2..4) capitals else token.take(2).replaceFirstChar { it.uppercaseChar() }
}
