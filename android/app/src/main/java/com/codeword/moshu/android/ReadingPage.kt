package com.codeword.moshu.android

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ReadingPage(
    model: MoshuModel, configure: () -> Unit, compose: (Pair<List<Word>, Int>) -> Unit, read: (Article) -> Unit,
) {
    var rotation by rememberSaveable { mutableIntStateOf(0) }
    val candidates by produceState(emptyList<Word>(), model.state.reviews, model.state.removed, model.books) {
        value = model.candidates()
    }
    val preview = selectReadingWords(candidates, model.state.reviews, rotation, System.currentTimeMillis())

    TabPage("阅读") {
        if (!model.aiConfigured) {
            Gap(24)
            Glyph("menu_book_outlined", 32)
            Gap(28)
            Ink("让单词回到语境里", 26, medium = true)
            Gap(16)
            Ink("连接你自己的 AI，用学过的词生成一篇短文。", 16, color = paper.muted, lineHeight = 24)
            Gap(32)
            Box(Modifier.fillMaxWidth().heightIn(min = 50.dp).clip(CircleShape).background(paper.surface)
                .border(1.dp, paper.primary, CircleShape).press(action = configure), contentAlignment = Alignment.Center) {
                Ink("配置 AI 阅读", 16, color = paper.primary, medium = true)
            }
            Gap(16)
            Ink("API Key 只保存在此设备。生成时，目标词和文章请求会发送给你选择的模型服务商，相关费用由服务商收取。",
                13, color = paper.muted, font = Typeface.System, lineHeight = 20)
            Gap(20)
            PaperCard(padding = 16.dp, spacing = 10.dp) {
                SoftTag("排版预览")
                val highlight = SpanStyle(color = paper.primary, textDecoration = TextDecoration.Underline)
                BasicText(buildAnnotatedString {
                    append("Good writing brings ")
                    withStyle(highlight) { append("clarity") }
                    append(" to a difficult idea. Some thoughts are ")
                    withStyle(highlight) { append("ephemeral") }
                    append(", but a sentence can keep them alive.")
                }, style = paperTextStyle(16, paper.ink, font = Typeface.English, lineHeight = 24))
                Ink("clarity · 清晰明澈   ephemeral · 转瞬即逝", 12, color = paper.muted)
            }
        } else {
            PaperCard(padding = 16.dp) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Ink("今日阅读", 20, Modifier.weight(1f), medium = true)
                    RefreshWords {
                        val next = selectReadingWords(candidates, model.state.reviews, rotation + 1, System.currentTimeMillis())
                        if (next.map { it.id }.toSet() == preview.map { it.id }.toSet()) model.postNotice("已经是当前最适合复现的词")
                        rotation++
                    }
                }
                Gap(8)
                Ink("把今天的词放进一篇值得读完的文章", 14, color = paper.muted)
                Gap(12)
                val info = when {
                    candidates.isEmpty() -> "先学习至少 3 个词，再把它们放进语境"
                    candidates.size < 3 -> "还差 " + (3 - candidates.size) + " 个词即可生成今日阅读"
                    else -> "优先复现到期词和最近学过的词"
                }
                Ink(info, 12, color = paper.muted, medium = true)
                if (preview.isNotEmpty()) {
                    Gap(12)
                    Tags(preview.take(5).map { it.word } + if (preview.size > 5) listOf("+" + (preview.size - 5)) else emptyList())
                }
                Gap(16)
                Primary(if (candidates.size < 3) "继续背词" else "选择目标词并生成", icon = "auto_stories_outlined") {
                    if (candidates.size < 3) model.selectTab(Tab.Learn) else compose(candidates to rotation)
                }
            }
            Gap(20)
            Section("阅读记录")
            Gap(12)
            if (model.state.articles.isEmpty()) {
                EmptyHint("auto_stories_outlined", "生成第一篇文章，让今天的单词在语境里再出现一次。")
            } else {
                model.state.articles.forEach { article ->
                    PaperCard(Modifier.press { read(article) }, padding = 16.dp, spacing = 10.dp) {
                        Ink(article.displayTitle, 20, maxLines = 2)
                        Ink(article.articleText.replace('\n', ' '), 13, color = paper.muted, maxLines = 3)
                        Tags(article.wordPool.take(4).map { it.word })
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            val date = localDay(article.createdAt)
                            Ink(date.monthValue.toString() + "/" + date.dayOfMonth + " · " + article.wordCount + " 词",
                                11, Modifier.weight(1f), color = paper.muted)
                            Level(article.level)
                        }
                    }
                    Gap(8)
                }
            }
        }
    }
}

@Composable
private fun RefreshWords(update: () -> Unit) {
    Row(
        Modifier.heightIn(min = 44.dp).clip(edge).background(paper.mutedSurface.copy(alpha = 0.5f))
            .press(action = update).padding(horizontal = 10.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Glyph("refresh_rounded", 18)
        Ink("换一批", 13, medium = true, font = Typeface.System)
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Tags(values: List<String>) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        values.forEach { SoftTag(it) }
    }
}

@Composable
private fun Level(value: String) = SoftTag(value.ifBlank { "B1" })

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ReadingComposer(
    model: MoshuModel, candidates: List<Word>, initialRotation: Int, initialSelection: List<String>,
    onSelection: (List<String>) -> Unit, back: () -> Unit, read: (Article) -> Unit,
) {
    var rotation by remember { mutableIntStateOf(initialRotation) }
    var selection by remember {
        mutableStateOf(
            if (initialSelection.isNotEmpty()) initialSelection.toSet()
            else selectReadingWords(candidates, model.state.reviews, initialRotation, System.currentTimeMillis()).map { it.id }.toSet(),
        )
    }
    LaunchedEffect(selection) { onSelection(selection.toList()) }
    var article by remember { mutableStateOf<Article?>(null) }
    var generating by remember { mutableStateOf(false) }
    var confirmCancel by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var request by remember { mutableStateOf<Job?>(null) }
    val scope = rememberCoroutineScope()
    val selected = candidates.filter { it.id in selection }
    val available = candidates.filterNot { it.id in selection }
    val close = { if (generating) confirmCancel = true else back() }
    BackHandler(onBack = close)

    Column(Modifier.fillMaxSize()) {
        Header("生成阅读", back = close, close = true)
        when {
            generating -> Column(
                Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 32.dp),
                verticalArrangement = Arrangement.spacedBy(24.dp),
            ) {
                val animation = rememberInfiniteTransition(label = "generation")
                val angle by animation.animateFloat(0f, 360f, infiniteRepeatable(tween(900, easing = LinearEasing), RepeatMode.Restart), label = "arc")
                val tint = paper.primary
                Canvas(Modifier.size(24.dp).semantics { contentDescription = "正在生成阅读" }) {
                    drawArc(tint, angle, 250f, useCenter = false, style = Stroke(width = 2.dp.toPx(), cap = StrokeCap.Round))
                }
                Ink("正在写入语境", 26, medium = true)
                Ink("正在准备短文、翻译和理解题，请稍候。", 15, color = paper.muted)
                Tags(selected.map { it.word })
            }
            article != null -> {
                val ready = checkNotNull(article)
                Box(Modifier.weight(1f).fillMaxWidth().padding(20.dp), contentAlignment = Alignment.Center) {
                    Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(24.dp)) {
                        PaperCard(Modifier.press { read(ready) }, padding = 24.dp) {
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Section("书 成", Modifier.weight(1f))
                                Level(ready.level)
                            }
                            Gap(20)
                            Ink(ready.displayTitle, 28)
                            Gap(12)
                            Ink("AI 阅读 · " + ready.wordCount + " 词", 13, color = paper.muted)
                            Gap(20)
                            Tags(ready.wordPool.take(10).map { it.word })
                        }
                        Primary("开始阅读", icon = "auto_stories_rounded") { read(ready) }
                    }
                }
            }
            else -> {
                Column(
                    Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState())
                        .padding(horizontal = 20.dp).padding(top = 20.dp, bottom = 32.dp),
                ) {
                    Row(verticalAlignment = Alignment.Top) {
                        Column(Modifier.weight(1f)) {
                            Ink("选择目标词", 32, medium = true)
                            Gap(8)
                            Ink("已选 " + selected.size + " / 10 · 点按可移除", 13, color = paper.muted, medium = true)
                        }
                        RefreshWords {
                            rotation++
                            val ids = selectReadingWords(candidates, model.state.reviews, rotation, System.currentTimeMillis()).map { it.id }.toSet()
                            if (ids == selection) model.postNotice("已经是当前最适合复现的词") else selection = ids
                        }
                    }
                    Gap(20)
                    WordChips(selected, true, model.state.reviews) { selection -= it.id }
                    if (available.isNotEmpty()) {
                        Gap(32)
                        Section("可替换词")
                        Gap(8)
                        Ink("这些词都来自你已经学过的内容", 12, color = paper.muted)
                        Gap(12)
                        WordChips(available, false, model.state.reviews) { if (selection.size < 10) selection += it.id }
                    }
                    error?.let {
                        Gap(20)
                        Ink(it, 13, Modifier.fillMaxWidth().background(paper.danger.copy(alpha = 0.08f), edge).padding(16.dp), color = paper.danger)
                    }
                }
                BottomStrip {
                    Primary(if (selected.size >= 3) "生成阅读 · " + selected.size + " 词" else "至少选择 3 个词",
                        icon = "auto_awesome_rounded", enabled = selected.size >= 3) {
                        generating = true
                        error = null
                        request = scope.launch {
                            try { article = model.generate(selected) }
                            catch (e: CancellationException) { throw e }
                            catch (_: Exception) { error = "生成失败，请稍后重试" }
                            finally { generating = false }
                        }
                    }
                }
            }
        }
    }

    if (confirmCancel) Confirm(
        "停止等待？", "离开后不会打开本次生成结果，服务商仍可能完成已经发出的请求。",
        "离开", "继续等待", dismiss = { confirmCancel = false }, action = { request?.cancel(); back() },
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun WordChips(words: List<Word>, selected: Boolean, reviews: Map<String, Review>, choose: (Word) -> Unit) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        words.forEach { word ->
            val due = (reviews[word.id]?.dueAt ?: Long.MAX_VALUE) <= System.currentTimeMillis()
            Row(
                Modifier.heightIn(min = 44.dp).clip(edge).background(if (selected) paper.primarySoft else paper.surface)
                    .border(0.8.dp, if (selected) paper.primary.copy(alpha = 0.28f) else paper.divider, edge)
                    .semantics { contentDescription = (if (selected) "移除目标词：" else "选择词：") + word.word }
                    .press { choose(word) }.padding(horizontal = 12.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Glyph(if (selected) if (due) "schedule_rounded" else "check_rounded" else "add_rounded", 16)
                Ink(word.word, 14, medium = true)
            }
        }
    }
}

@Composable
internal fun ArticleReader(model: MoshuModel, article: Article, back: () -> Unit) {
    var translation by rememberSaveable(article.id) { mutableStateOf(false) }
    var wordList by remember { mutableStateOf(false) }
    var definition by remember { mutableStateOf<Word?>(null) }
    var answers by remember(article.id) { mutableStateOf<Map<Int, Int>>(emptyMap()) }
    DisposableEffect(article.id) { onDispose(model::stopAudio) }

    Column(Modifier.fillMaxSize()) {
        Header("阅读", back)
        Column(
            Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp).padding(top = 16.dp, bottom = 40.dp),
        ) {
            Ink(article.displayTitle, 30, medium = true)
            Gap(16)
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                Level(article.level)
                Ink("AI 阅读 · " + article.wordCount + " 词", 14, color = paper.muted)
            }
            Gap(24)
            ArticleText(article) { definition = it }
            if (translation) {
                Gap(20)
                Ink(article.translationText.ifBlank { "这篇历史文章没有保存译文。重新生成文章后可使用逐篇译文。" },
                    15, color = paper.muted, medium = true, lineHeight = 28)
            }
            if (article.questions.isNotEmpty()) {
                Gap(24)
                Comprehension(article.questions, answers) { index, choice ->
                    if (index !in answers) answers += index to choice
                }
            }
        }

        BottomStrip {
            ReaderAction("volume_up_outlined", "朗读", Modifier.weight(1f), paper.primary) { model.readAloud(article.articleText) }
            ReaderAction("article_outlined", "生词表", Modifier.weight(1f), paper.muted) { wordList = true }
            ReaderAction(if (translation) "visibility_off_outlined" else "visibility_outlined", "翻译",
                Modifier.weight(1f), if (translation) paper.primary else paper.muted) { translation = !translation }
        }
    }

    if (wordList) BottomSheet({ wordList = false }) {
        Section("本篇生词")
        Gap(12)
        Column(Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState())) {
            article.wordPool.forEach { word ->
                Row(Modifier.fillMaxWidth().padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f).press { wordList = false; definition = word }, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Ink(word.word, 19)
                        Ink(word.translation, 14, color = paper.muted, maxLines = 2)
                    }
                    IconControl("volume_up_outlined", "播放发音", tinted = false) { model.speak(word) }
                }
            }
        }
    }
    definition?.let { word ->
        BottomSheet({ definition = null }) {
            Row(verticalAlignment = Alignment.Bottom) {
                Ink(word.word, 28, Modifier.weight(1f))
                IconControl("volume_up_outlined", "播放发音", tinted = false) { model.speak(word) }
            }
            if (word.phonetic.isNotBlank()) {
                Gap(6)
                Ink(word.phonetic, 15, color = paper.muted)
            }
            Gap(12)
            Ink(word.translation.ifBlank { "暂无释义" }, 17, medium = true, font = Typeface.System, lineHeight = 24)
            Gap(20)
        }
    }
}

@Composable
private fun ArticleText(article: Article, show: (Word) -> Unit) {
    val tint = paper.primary
    val onWord by rememberUpdatedState(show)
    val text = remember(article, tint) {
        val entries = article.wordPool.filter { it.word.isNotBlank() }.associateBy { it.word.lowercase() }
        val pattern = entries.keys.sortedByDescending(String::length).joinToString("|") { Regex.escape(it) }
        buildAnnotatedString {
            var cursor = 0
            if (pattern.isNotBlank()) "\\b(?:$pattern)\\b".toRegex(RegexOption.IGNORE_CASE)
                .findAll(article.articleText).forEach { match ->
                    append(article.articleText.substring(cursor, match.range.first))
                    val word = entries[match.value.lowercase()]
                    if (word == null) append(match.value) else {
                        withLink(LinkAnnotation.Clickable(word.id,
                            TextLinkStyles(style = SpanStyle(color = tint, textDecoration = TextDecoration.Underline)),
                            linkInteractionListener = { onWord(word) })) { append(match.value) }
                    }
                    cursor = match.range.last + 1
                }
            append(article.articleText.substring(cursor))
        }
    }
    BasicText(text, Modifier.fillMaxWidth(), style = paperTextStyle(18, paper.ink, font = Typeface.English, lineHeight = 33))
}

@Composable
private fun ReaderAction(
    icon: String, title: String, modifier: Modifier, tint: androidx.compose.ui.graphics.Color, action: () -> Unit,
) {
    Column(
        modifier.heightIn(min = 58.dp).press(action = action).padding(vertical = 6.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Glyph(icon, 23, tint)
        Ink(title, 12, medium = true)
    }
}

@Composable
private fun Comprehension(questions: List<ReadingQuestion>, answers: Map<Int, Int>, choose: (Int, Int) -> Unit) {
    PaperCard(spacing = 16.dp) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Glyph("quiz_outlined", 18)
            Section("阅读理解", Modifier.weight(1f))
            if (answers.size == questions.size) {
                val correct = answers.count { (index, answer) -> questions[index].correct == answer }
                Ink(correct.toString() + " / " + questions.size, 13, color = if (correct == questions.size) paper.primary else paper.warning, medium = true)
            }
        }
        questions.forEachIndexed { index, question ->
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Ink((index + 1).toString() + ". " + question.q, 14, medium = true)
                question.options.forEachIndexed { choice, option ->
                    val selected = answers[index] == choice
                    val right = choice == question.correct
                    val tone = if (right) paper.primary else paper.danger
                    val backdrop = when {
                        selected && right -> paper.primarySoft
                        selected -> paper.danger.copy(alpha = 0.08f)
                        index in answers && right -> paper.primarySoft.copy(alpha = 0.42f)
                        else -> paper.surface
                    }
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 44.dp).clip(edge).background(backdrop)
                            .border(0.8.dp, if (selected) tone else paper.divider, edge)
                            .testTag("reading-answer-$index-$choice").press(index !in answers) { choose(index, choice) }
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Ink(option, 13, Modifier.weight(1f), color = if (selected && !right) tone else paper.ink, medium = true)
                        if (selected) Glyph(if (right) "check_circle_rounded" else "cancel_rounded", 16, tone)
                    }
                }
            }
        }
    }
}
