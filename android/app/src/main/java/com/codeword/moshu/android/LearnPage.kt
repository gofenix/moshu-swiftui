package com.codeword.moshu.android

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.keyframes
import androidx.compose.animation.core.tween
import android.provider.Settings
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.roundToInt

@Composable
internal fun LearnPage(model: MoshuModel, keyboard: Boolean) {
    val frame = model.study
    val cards = model.state.preferences.cards
    val q = frame.current
    Column(Modifier.fillMaxSize().navigationBarsPadding().padding(bottom = if (keyboard) 0.dp else 84.dp)) {
        Box(Modifier.weight(1f).fillMaxWidth()) {
            when {
                model.loading -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Ink("正在打开词书", 16, color = paper.muted)
                }
                q == null -> Column(
                    Modifier.align(Alignment.Center).padding(horizontal = 24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Glyph("inbox_outlined", 38, paper.muted)
                    Gap(20)
                    Ink("当前没有待学单词", 20, medium = true)
                    Gap(8)
                    Ink("可以去阅读巩固，或选择其他词书", 14, color = paper.muted)
                    Gap(12)
                    Row {
                        SmallAction("去阅读") { model.selectTab(Tab.Reading) }
                        SmallAction("选择词书") { model.selectTab(Tab.Books) }
                    }
                }
                cards && !frame.wrong -> Cards(model, q, frame.previous, frame.next)
                else -> QuizStage(model, q, frame.wrong)
            }

            Column(Modifier.align(Alignment.TopStart).padding(start = 24.dp, end = 72.dp, top = 10.dp)) {
                Ink("墨书", 28, medium = true)
                Ink(model.book?.name ?: "单词", 12, color = paper.muted, font = Typeface.System, maxLines = 1)
            }
            if (q != null && !model.loading) {
                val label = if (cards) "切换到选择题" else "切换到卡片"
                LiquidGlassSurface(
                    CircleShape,
                    Modifier.align(Alignment.TopEnd).padding(top = 12.dp, end = 24.dp).size(44.dp)
                        .testTag("learning-mode").semantics { contentDescription = label }.press {
                            model.setPreferences(model.state.preferences.copy(learningMode = if (cards) "quiz" else "swipe"))
                        },
                ) {
                    Glyph(if (cards) "quiz_outlined" else "swipe_vertical_rounded", 22, paper.muted)
                }
            }
        }

        if (q != null && !frame.wrong && !model.loading) {
            val mastery = model.state.reviews[q.word.id]?.mastery ?: "新词"
            val tone = if (mastery == "熟悉" || mastery == "认识") paper.primary else paper.muted
            Row(
                Modifier.fillMaxWidth().heightIn(min = 31.dp).testTag("card-meta").padding(bottom = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Ink(mastery, 12, color = tone)
                Ink("·", 12, color = paper.divider)
                Ink((frame.index + 1).toString() + " / " + frame.size, 12, color = paper.muted, font = Typeface.English)
            }
        }
    }
}

@Composable
private fun rememberReduceMotion(): Boolean {
    val scale = Settings.Global.getFloat(
        LocalContext.current.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f,
    )
    return reducesStudyMotion(scale)
}

@Composable
private fun QuizStage(model: MoshuModel, question: Question, wrong: Boolean) {
    val density = LocalDensity.current
    val reduceMotion = rememberReduceMotion()
    AnimatedContent(
        targetState = question to wrong,
        modifier = Modifier.fillMaxSize(),
        contentKey = { (q, correction) -> q.id to correction },
        transitionSpec = {
            val motion = studyMotion(reduceMotion, revealingWrong = targetState.second)
            when {
                motion.scale -> (fadeIn(tween(200)) + scaleIn(tween(200), initialScale = 0.985f)) togetherWith fadeOut(tween(150))
                motion.slide -> (fadeIn(tween(230)) + slideInVertically(tween(230)) { with(density) { 26.dp.roundToPx() } }) togetherWith
                    (fadeOut(tween(150)) + slideOutVertically(tween(150)) { with(density) { -18.dp.roundToPx() } })
                else -> EnterTransition.None togetherWith ExitTransition.None
            }
        },
        label = "study page",
    ) { (q, correction) ->
        if (correction) WrongPage(model, q) else Quiz(model, q)
    }
}

@Composable
private fun WordHeader(word: Word, play: () -> Unit) {
    val size = (48 * 10.0 / word.word.length.coerceAtLeast(10)).roundToInt().coerceAtLeast(18)
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        Ink(
            word.word, size, Modifier.fillMaxWidth().testTag("question-prompt"),
            font = Typeface.English, align = TextAlign.Center, lineHeight = (size * 1.30).toInt(),
        )
        Gap(8)
        LiquidGlassSurface(CircleShape, Modifier.heightIn(min = 44.dp)
            .semantics { contentDescription = "播放发音" }.press(action = play)) {
            Row(Modifier.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (word.phonetic.isNotBlank()) Ink(word.phonetic, 15, color = paper.muted)
                Glyph("volume_up_outlined", 16, paper.primary)
                if (word.phonetic.isBlank()) Ink("发音", 13, color = paper.muted)
            }
        }
    }
}

@Composable
private fun BigSpeaker(play: () -> Unit) {
    Box(Modifier.size(120.dp).clip(CircleShape).background(paper.mutedSurface), contentAlignment = Alignment.Center) {
        IconControl("volume_up_rounded", "播放发音", size = 120.dp, glyphSize = 48, tinted = false, action = play)
    }
}

@Composable
private fun Quiz(model: MoshuModel, question: Question) {
    val reduceMotion = rememberReduceMotion()
    var chosen by remember(question.id) { mutableIntStateOf(-1) }
    var typed by remember(question.id) { mutableStateOf("") }
    var focused by remember(question.id) { mutableStateOf(false) }
    val keyboard = LocalSoftwareKeyboardController.current
    val focus = LocalFocusManager.current
    val requester = remember(question.id) { FocusRequester() }
    val haptic = LocalHapticFeedback.current
    val insets = WindowInsets.ime.getBottom(LocalDensity.current)
    val compact = question.kind == QuestionKind.Spelling && (focused || insets > 0)
    val submit = {
        if (typed.isNotBlank()) {
            focus.clearFocus()
            keyboard?.hide()
            model.answer(if (typed.trim().equals(question.word.word.trim(), ignoreCase = true)) if (question.retry) 3 else 4 else 0, question = question)
        }
    }

    LaunchedEffect(question.id, chosen) {
        if (chosen >= 0) {
            val right = chosen == question.correctIndex
            if (!reduceMotion) delay(if (right) 120 else 100)
            model.answer(if (right) if (question.retry) 3 else 4 else 0, question = question)
            chosen = -1
        }
    }
    LaunchedEffect(question.id) {
        if (question.kind == QuestionKind.Spelling) {
            requester.requestFocus()
            keyboard?.show()
        }
    }

    BoxWithConstraints(Modifier.fillMaxSize().padding(horizontal = 24.dp)) {
        val height = maxHeight
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
            Spacer(Modifier.height(if (compact) 72.dp else (height * 0.14f).coerceAtLeast(66.dp)))
            val formatHeight = if (compact) 64.dp else (height * 0.34f).coerceAtLeast(195.dp)
            Column(
                Modifier.fillMaxWidth().heightIn(min = formatHeight),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = if (question.kind == QuestionKind.Meaning) Arrangement.Top else Arrangement.Center,
            ) {
                when (question.kind) {
                    QuestionKind.Meaning -> {
                        WordHeader(question.word) { model.speak(question.word) }
                        Gap(20)
                        Ink("最符合该单词意思的是？", 16, align = TextAlign.Center)
                    }
                    QuestionKind.Word -> {
                        Meaning(question.word)
                        Gap(12)
                        Ink("选择对应的英文", 13, color = paper.subtle)
                    }
                    QuestionKind.Listening -> {
                        BigSpeaker { model.speak(question.word) }
                        Gap(16)
                        Ink("点击播放发音", 13, color = paper.subtle)
                    }
                    QuestionKind.Spelling -> if (compact) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Box(Modifier.weight(1f)) { Meaning(question.word, 19) }
                            IconControl("volume_up_outlined", "播放发音") { model.speak(question.word) }
                        }
                    } else {
                        Meaning(question.word)
                        Gap(16)
                        BigSpeaker { model.speak(question.word) }
                        Gap(12)
                        Ink("听音或根据释义拼写", 13, color = paper.muted)
                    }
                }
            }
            if (question.kind == QuestionKind.Spelling) {
                Gap(12)
                PaperInput(
                    typed, { typed = it }, "输入英文单词",
                    Modifier.testTag("spelling-answer").focusRequester(requester).onFocusChanged { focused = it.isFocused },
                    keyboard = KeyboardOptions(autoCorrectEnabled = false, keyboardType = KeyboardType.Ascii, imeAction = ImeAction.Done),
                    actions = KeyboardActions(onDone = { submit() }), leading = "keyboard_rounded", font = Typeface.English,
                )
                Gap(12)
                Primary("确认", enabled = typed.isNotBlank(), action = submit)
            } else {
                val optionHeight = (height * 0.087f).coerceIn(49.dp, 68.dp)
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    question.options.forEachIndexed { index, option ->
                        StudyOption(
                            index, option, optionHeight,
                            picked = chosen == index, correct = index == question.correctIndex,
                            showCorrect = chosen >= 0, enabled = chosen < 0, reduceMotion = reduceMotion,
                        ) {
                            haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            chosen = index
                        }
                    }
                }
            }
            Gap(12)
        }
    }
}

@Composable
private fun Meaning(word: Word, base: Int = 26) {
    val display = displayMeaning(word.translation)
    val size = (base * 12.0 / display.length.coerceAtLeast(12)).roundToInt().coerceAtLeast(18)
    Ink(display, size, Modifier.fillMaxWidth().testTag("question-prompt"), medium = true, align = TextAlign.Center, lineHeight = size + 9)
}

@Composable
private fun StudyOption(
    index: Int, option: String, height: androidx.compose.ui.unit.Dp,
    picked: Boolean, correct: Boolean, showCorrect: Boolean, enabled: Boolean, reduceMotion: Boolean, action: () -> Unit,
) {
    val tone = if (correct) paper.primary else paper.danger
    val background = when {
        picked && correct -> paper.primarySoft
        picked -> paper.danger.copy(alpha = 0.09f)
        showCorrect && correct -> paper.primarySoft.copy(alpha = 0.40f)
        else -> paper.surface
    }
    val shake = remember { Animatable(0f) }
    LaunchedEffect(picked, correct, reduceMotion) {
        if (picked && !correct && !reduceMotion) {
            shake.animateTo(0f, keyframes {
                durationMillis = 100
                -3f at 18
                3f at 42
                -1.5f at 68
                0f at 100
            })
        } else shake.snapTo(0f)
    }
    Row(
        Modifier.fillMaxWidth().heightIn(min = height).testTag("answer-$index")
            .graphicsLayer { translationX = shake.value.dp.toPx() }
            .letterpress(RoundedCornerShape(10.dp), background,
                if (picked || showCorrect && correct) tone else paper.hairline,
                if (picked || showCorrect && correct) 1.dp else 0.5.dp)
            .press(enabled, action = action).padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Ink(('A' + index).toString(), 15, Modifier.width(22.dp), color = paper.subtle, font = Typeface.English)
        Box(Modifier.size(0.5.dp, 18.dp).background(paper.divider))
        Ink(cjkPunctuation(option), 16, Modifier.weight(1f), color = if (picked && !correct) tone else paper.ink)
        if (picked) Glyph(if (correct) "check_circle_outline" else "cancel_rounded", 18, tone)
    }
}

@Composable
private fun WrongPage(model: MoshuModel, question: Question) {
    var remove by remember(question.id) { mutableStateOf(false) }
    Column(Modifier.fillMaxSize().padding(horizontal = 24.dp)) {
        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(top = 77.dp, bottom = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            WordHeader(question.word) { model.speak(question.word) }
            Gap(14)
            Box(Modifier.size(36.dp, 0.5.dp).background(paper.divider))
            Gap(14)
            Ink(displayMeaning(question.word.translation), 18, Modifier.fillMaxWidth().testTag("reveal-meaning"),
                align = TextAlign.Center, medium = true, lineHeight = 25)
            Example(model, question.word, 24)
            Gap(12)
            Row(verticalAlignment = Alignment.CenterVertically) {
                SmallAction(if (question.word.id in model.state.favorites) "已收藏" else "收藏",
                    Modifier.testTag("favorite-word")) { model.favorite(question.word) }
                Ink(" · ", 14, color = paper.subtle)
                SmallAction("移出本轮", Modifier.testTag("remove-word"), paper.muted) { remove = true }
            }
        }
        Primary("继续", Modifier.testTag("continue-after-wrong")) { model.continueAfterWrong() }
        Gap(12)
    }
    if (remove) Confirm(
        "移除该词？", "「" + question.word.word + "」将不再出现在学习队列中。", "移除",
        dismiss = { remove = false }, action = { remove = false; model.remove(question.word) },
    )
}

@Composable
private fun Cards(model: MoshuModel, question: Question, previous: Word?, next: Word?) {
    var offset by remember(question.id) { mutableFloatStateOf(0f) }
    var moving by remember(question.id) { mutableStateOf(false) }
    val haptics = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val density = LocalDensity.current
    val largeText = density.fontScale > 1.25f
    val reduceMotion = rememberReduceMotion()
    BoxWithConstraints(Modifier.fillMaxSize().clipToBounds()) {
        val height = with(density) { maxHeight.toPx() }.coerceAtLeast(1f)
        val minimumTravel = with(density) { 20.dp.toPx() }
        val minVelocity = with(density) { 580.dp.toPx() }
        val top = (maxHeight * 0.14f).coerceAtLeast(68.dp)
        Box(
            Modifier.fillMaxSize().testTag("swipe-page").semantics {
                customActions = buildList {
                    if (next != null) add(CustomAccessibilityAction("下一个") { model.swipe(true, question); true })
                    if (previous != null) add(CustomAccessibilityAction("上一个") { model.swipe(false, question); true })
                }
            }.pointerInput(question.id, height, previous?.id, next?.id, reduceMotion) {
                var travel = 0f
                var tracker = VelocityTracker()
                var detent = false
                detectVerticalDragGestures(
                    onDragStart = { travel = 0f; tracker = VelocityTracker(); detent = false },
                    onVerticalDrag = { change, delta ->
                        if (!moving) {
                            change.consume()
                            tracker.addPosition(change.uptimeMillis, change.position)
                            travel += delta
                            val atEdge = travel > 0 && previous == null || travel < 0 && next == null
                            if (!reduceMotion) {
                                offset = if (atEdge) travel * 0.30f else travel
                                if (!atEdge && !detent && abs(offset) > height * 0.14f) {
                                    detent = true
                                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                }
                            }
                        }
                    },
                    onDragCancel = { if (!moving) offset = 0f },
                    onDragEnd = {
                        if (!moving) {
                            val velocity = tracker.calculateVelocity().y.coerceIn(-4 * minVelocity, 4 * minVelocity)
                            val projected = travel + velocity * 0.22f
                            val forward = next != null && travel < -minimumTravel && (projected < -height * 0.18f || velocity < -minVelocity)
                            val back = previous != null && travel > minimumTravel && (projected > height * 0.18f || velocity > minVelocity)
                            val motion = studyMotion(reduceMotion, revealingWrong = false)
                            if (!motion.slide) {
                                if ((forward || back) && motion.commitsAnswer) model.swipe(forward, question)
                                offset = 0f
                            } else {
                                moving = true
                                scope.launch {
                                    val target = if (forward) -height else if (back) height else 0f
                                    Animatable(offset).animateTo(target, tween(if (forward || back) 230 else 170)) { offset = value }
                                    if (forward || back) model.swipe(forward, question)
                                    offset = 0f
                                    moving = false
                                }
                            }
                        }
                    },
                )
            },
        ) {
            fun Modifier.cardPhysics(incoming: Boolean) = if (reduceMotion) this else graphicsLayer {
                val progress = (abs(offset) / height).coerceIn(0f, 1f)
                val scale = if (incoming) 0.965f + progress * 0.035f else 1f - progress * 0.035f
                scaleX = scale
                scaleY = scale
                if (!incoming) alpha = 1f - progress * 0.14f
            }
            if (previous != null && offset > 0f) CardContent(
                model, previous, top, Modifier.offset { IntOffset(0, (-height + offset).roundToInt()) }
                    .cardPhysics(incoming = true).semantics { hideFromAccessibility() }, false, false,
            )
            if (next != null && offset < 0f) CardContent(
                model, next, top, Modifier.offset { IntOffset(0, (height + offset).roundToInt()) }
                    .cardPhysics(incoming = true).semantics { hideFromAccessibility() }, false, false,
            )
            CardContent(model, question.word, top, Modifier.offset { IntOffset(0, offset.roundToInt()) }.cardPhysics(incoming = false), true, largeText)
        }
    }
}

@Composable
private fun CardContent(
    model: MoshuModel, word: Word, top: androidx.compose.ui.unit.Dp, modifier: Modifier,
    active: Boolean, scrollable: Boolean,
) {
    Column(
        modifier.fillMaxSize().background(paper.paper).padding(horizontal = 24.dp)
            .then(if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Spacer(Modifier.height(top))
        WordHeader(word) { if (active) model.speak(word) }
        if (word.pos.isNotBlank()) {
            Gap(10)
            Ink(word.pos, 13, color = paper.subtle)
        }
        Gap(24)
        word.translations.ifEmpty { listOf(word.translation) }.forEach { sense ->
            Ink(displayMeaning(sense), 18, Modifier.fillMaxWidth().padding(vertical = 4.dp), medium = true,
                align = TextAlign.Center, lineHeight = 25)
        }
        if (active) Example(model, word, 20)
    }
}

@Composable
private fun Example(model: MoshuModel, word: Word, space: Int) {
    val example by produceState<Cue?>(null, word.id) {
        value = try { model.example(word) }
        catch (e: kotlinx.coroutines.CancellationException) { throw e }
        catch (_: Exception) { null }
    }
    example?.let { item ->
        Gap(space)
        PaperCard(padding = 16.dp, spacing = 8.dp) {
            Ink(item.text, 14, font = Typeface.English, lineHeight = 20)
            if (item.translation.isNotBlank()) Ink(item.translation, 13, color = paper.muted)
        }
    }
}
