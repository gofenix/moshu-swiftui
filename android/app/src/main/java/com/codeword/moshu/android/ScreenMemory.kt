package com.codeword.moshu.android

import androidx.compose.runtime.saveable.Saver
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString

/** What the reader, composer, and unsaved AI form are showing. Activity recreation restores this object. */
@Serializable
enum class ShownScreen { Tabs, Ai, Composer, Article }

@Serializable
data class ScreenMemory(
    val screen: ShownScreen = ShownScreen.Tabs,
    val article: Article? = null,
    val composerCandidates: List<Word> = emptyList(),
    val composerRotation: Int = 0,
    val composerSelection: List<String> = emptyList(),
    val aiBaseURL: String = "",
    val aiModel: String = "",
    val aiKeyDraft: String = "",
    val aiProvider: String = "",
    val aiAdvanced: Boolean = false,
)

internal fun saveScreen(memory: ScreenMemory): String = json.encodeToString(memory)

internal fun restoreScreen(saved: String): ScreenMemory = json.decodeFromString(saved)

internal val screenMemorySaver = Saver<ScreenMemory, String>(
    save = { saveScreen(it) },
    restore = { restoreScreen(it) },
)
