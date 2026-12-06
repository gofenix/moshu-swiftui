package com.codeword.moshu.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat
import androidx.lifecycle.ViewModelProvider
import kotlinx.coroutines.delay

class MainActivity : ComponentActivity() {
    private val model by lazy { ViewModelProvider(this)[MoshuModel::class.java] }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            val dark = isSystemInDarkTheme()
            SideEffect {
                val bars = WindowCompat.getInsetsController(window, window.decorView)
                bars.isAppearanceLightStatusBars = !dark
                bars.isAppearanceLightNavigationBars = !dark
            }
            PaperTheme(dark) { MoshuApp(model) }
        }
    }

    override fun onStop() {
        model.stopAudio()
        super.onStop()
    }
}

@Composable
@OptIn(ExperimentalComposeUiApi::class, ExperimentalLayoutApi::class)
private fun MoshuApp(model: MoshuModel) {
    var memory by rememberSaveable(stateSaver = screenMemorySaver) { mutableStateOf(ScreenMemory()) }
    val pop: () -> Unit = {
        model.stopAudio()
        memory = memory.copy(screen = ShownScreen.Tabs)
    }
    val tabState = rememberSaveableStateHolder()
    val keyboard = WindowInsets.ime.getBottom(LocalDensity.current) > 0

    LaunchedEffect(model.notice) {
        if (model.notice != null) {
            delay(4000)
            model.postNotice(null)
        }
    }
    BackHandler(memory.screen != ShownScreen.Tabs, onBack = pop)

    val paperLayer = rememberGraphicsLayer()
    val backdrop = rememberGraphicsLayer()
    val isTabs = memory.screen == ShownScreen.Tabs
    val safeTopAndSides = WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal)
    val imeInsets = WindowInsets.ime
    val navigationInsets = WindowInsets.navigationBars
    val pageInsets = if (isTabs) safeTopAndSides.union(imeInsets)
        else safeTopAndSides.union(navigationInsets).union(imeInsets)
    // Preserve the inset consumer when routes change. Inserting a consumer before
    // imePadding can make Compose's consumed-insets providers feed back into each other.
    val stablePageInsets = remember { MutableWindowInsets(pageInsets) }
    SideEffect { stablePageInsets.insets = pageInsets }

    Box(Modifier.fillMaxSize().semantics { testTagsAsResourceId = true }) {
        Box(Modifier.matchParentSize().drawWithContent {
            paperLayer.record { this@drawWithContent.drawContent() }
            if (!isTabs) drawLayer(paperLayer)
        }) { PaperBackdrop(Modifier.fillMaxSize()) }

        Box(Modifier.fillMaxSize().drawWithContent {
            if (isTabs) {
                backdrop.record {
                    drawLayer(paperLayer)
                    this@drawWithContent.drawContent()
                }
                drawLayer(backdrop)
            } else {
                drawContent()
            }
        }.windowInsetsPadding(stablePageInsets)) {
            CompositionLocalProvider(LocalGlassBackdrop provides paperLayer) {
                when (memory.screen) {
                    ShownScreen.Ai -> AiSettingsPage(model, memory, { next ->
                        memory = memory.copy(
                            screen = ShownScreen.Ai, aiBaseURL = next.aiBaseURL, aiModel = next.aiModel,
                            aiKeyDraft = next.aiKeyDraft, aiProvider = next.aiProvider, aiAdvanced = next.aiAdvanced,
                        )
                    }, pop)
                    ShownScreen.Composer -> ReadingComposer(
                        model, memory.composerCandidates, memory.composerRotation, memory.composerSelection,
                        { ids -> memory = memory.copy(composerSelection = ids) }, pop,
                    ) { article -> memory = memory.copy(screen = ShownScreen.Article, article = article) }
                    ShownScreen.Article -> {
                        val article = memory.article
                        if (article == null) {
                            LaunchedEffect(Unit) { memory = memory.copy(screen = ShownScreen.Tabs) }
                        } else {
                            ArticleReader(model, article, pop)
                        }
                    }
                    ShownScreen.Tabs -> Box(Modifier.fillMaxSize()) {
                        tabState.SaveableStateProvider(model.tab.name) {
                            when (model.tab) {
                                Tab.Learn -> LearnPage(model, keyboard)
                                Tab.Reading -> ReadingPage(
                                    model,
                                    {
                                        val provider = Provider.matching(model.state.ai.baseURL)
                                        memory = memory.copy(
                                            screen = ShownScreen.Ai,
                                            aiBaseURL = model.state.ai.baseURL,
                                            aiModel = model.state.ai.model,
                                            aiKeyDraft = "",
                                            aiProvider = provider.name,
                                            aiAdvanced = provider == Provider.all.last(),
                                        )
                                    },
                                    { (candidates, rotation) ->
                                        memory = memory.copy(
                                            screen = ShownScreen.Composer,
                                            composerCandidates = candidates,
                                            composerRotation = rotation,
                                            composerSelection = selectReadingWords(
                                                candidates, model.state.reviews, rotation, System.currentTimeMillis(),
                                            ).map { it.id },
                                        )
                                    },
                                ) { article -> memory = memory.copy(screen = ShownScreen.Article, article = article) }
                                Tab.Statistics -> StatisticsPage(model)
                                Tab.Books -> BooksPage(model)
                                Tab.Settings -> SettingsPage(model) {
                                    val provider = Provider.matching(model.state.ai.baseURL)
                                    memory = memory.copy(
                                        screen = ShownScreen.Ai,
                                        aiBaseURL = model.state.ai.baseURL,
                                        aiModel = model.state.ai.model,
                                        aiKeyDraft = "",
                                        aiProvider = provider.name,
                                        aiAdvanced = provider == Provider.all.last(),
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }

        if (isTabs && !keyboard) {
            CompositionLocalProvider(LocalGlassBackdrop provides backdrop) {
                Navigation(model.tab, model::selectTab, Modifier.align(Alignment.BottomCenter)
                    .navigationBarsPadding().padding(horizontal = 16.dp, vertical = 6.dp)
                    .fillMaxWidth().height(72.dp))
            }
        }

        model.notice?.let {
            Ink(
                it, 14, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 87.dp, start = 20.dp, end = 20.dp)
                    .background(paper.ink, RoundedCornerShape(32.dp)).padding(horizontal = 20.dp, vertical = 12.dp),
                color = paper.paper, font = Typeface.System,
            )
        }
    }

    model.error?.let { message ->
        Confirm("操作未完成", message, "好", destructive = false, dismiss = model::dismissError, action = model::dismissError)
    }
}

@Composable
private fun Navigation(selectedTab: Tab, select: (Tab) -> Unit, modifier: Modifier) {
    val haptics = LocalHapticFeedback.current
    val dark = darkPaper
    LiquidGlassSurface(CircleShape, modifier) {
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val slot = maxWidth / Tab.entries.size
            val position by animateDpAsState(slot * selectedTab.ordinal,
                spring(stiffness = Spring.StiffnessMediumLow, dampingRatio = 0.85f), label = "dock selection")
            Box(Modifier.offset(x = position).width(slot).fillMaxHeight()
                .padding(horizontal = 4.dp, vertical = 6.dp)
                .background(paper.ink.copy(alpha = if (dark) 0.12f else 0.065f), CircleShape))
            Row(Modifier.fillMaxSize()) {
                Tab.entries.forEach { tab ->
                    val selected = selectedTab == tab
                    val tint = if (selected) paper.primary else paper.muted
                    Column(
                        Modifier.weight(1f).fillMaxHeight().testTag("tab-" + tab.label)
                            .semantics { this.selected = selected }.press(role = Role.Tab) {
                                if (!selected) haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                select(tab)
                            }.padding(vertical = 8.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        TabSymbol(tab, tint, filled = selected)
                        Ink(tab.label, 10, color = tint, medium = true, font = Typeface.System)
                    }
                }
            }
        }
    }
}
