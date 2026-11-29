package com.codeword.moshu.android

import androidx.activity.compose.BackHandler
import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.net.SocketTimeoutException

@Composable
internal fun SettingsPage(model: MoshuModel, openAi: () -> Unit) {
    var clearing by remember { mutableStateOf(false) }
    val uri = LocalUriHandler.current
    val options = model.state.preferences
    TabPage("设置") {
        Section("偏好设置")
        Gap(12)
        Ink("只保留会影响学习体验的配置", 14, color = paper.muted, medium = true)
        Gap(20)
        Section("高级题型")
        Gap(8)
        PaperCard(padding = 0.dp, spacing = 8.dp) {
            SettingRow("keyboard_rounded", "手动拼写", "输入完整英文单词",
                Modifier.testTag("spelling-toggle").toggleable(options.spellingEnabled, role = Role.Switch) {
                    model.setPreferences(options.copy(spellingEnabled = it))
                }) { PaperSwitch(options.spellingEnabled) }
            Rule(Modifier.padding(horizontal = 16.dp))
            SettingRow("hearing_rounded", "听音选择", "听发音后选择正确释义",
                Modifier.testTag("listening-toggle").toggleable(options.listeningEnabled, role = Role.Switch) {
                    model.setPreferences(options.copy(listeningEnabled = it))
                }) { PaperSwitch(options.listeningEnabled) }
        }
        Gap(20)
        Section("AI")
        Gap(8)
        PaperCard(padding = 0.dp) {
            val configured = model.aiConfigured
            SettingRow(
                "bolt_rounded", "AI 阅读配置",
                if (configured) (model.state.ai.model + " · " + model.keyMask).trimEnd(' ', '·') else "需要自备模型 API Key，费用由服务商收取",
                Modifier.testTag("ai-settings").press(action = openAi),
            ) {
                Ink(if (configured) "已连接" else "未配置", 12, color = if (configured) paper.primary else paper.subtle, medium = true)
                Glyph("chevron_right_rounded", 20, paper.subtle)
            }
        }
        Gap(20)
        Section("数据")
        Gap(8)
        PaperCard(padding = 0.dp, spacing = 8.dp) {
            SettingRow("folder_outlined", "本地数据", "学习记录仅保存在此设备")
            Rule(Modifier.padding(horizontal = 16.dp))
            SettingRow("delete_outline_rounded", "清理学习数据", "保留 AI 配置、当前词书和学习偏好",
                Modifier.testTag("clear-learning-data").press { clearing = true }, destructive = true)
        }
        Gap(20)
        Section("关于")
        Gap(8)
        PaperCard(padding = 0.dp, spacing = 8.dp) {
            val links = listOf(
                Triple("privacy_tip_outlined", "隐私政策", "了解数据处理和删除方式"),
                Triple("support_agent_rounded", "技术支持", "问题反馈与联系方式"),
                Triple("source_outlined", "数据与开源来源", "查看词书和开源组件说明"),
            )
            links.forEachIndexed { index, (icon, name, description) ->
                val page = if (index == 0) "privacy" else "support"
                SettingRow(icon, name, description, Modifier.press {
                    runCatching { uri.openUri("https://gofenix.github.io/codeword/$page/") }
                        .onFailure { model.postNotice("无法打开链接") }
                }) { Glyph("chevron_right_rounded", 20, paper.subtle) }
                if (index < links.lastIndex) Rule(Modifier.padding(horizontal = 16.dp))
            }
        }
        Gap(48)
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Ink("墨书 · 本地优先背单词", 12, color = paper.muted, medium = true)
            Ink("v" + BuildConfig.VERSION_NAME, 11, color = paper.muted, medium = true)
        }
    }
    if (clearing) Confirm(
        "清理学习数据",
        "将清空背词记录、统计、收藏、已移除词和阅读历史。AI 配置、当前词书和学习偏好会保留。",
        "清理", dismiss = { clearing = false }, action = { clearing = false; model.clearLearning() },
    )
}

@Composable
private fun SettingRow(
    icon: String, title: String, subtitle: String, modifier: Modifier = Modifier,
    destructive: Boolean = false, trailing: @Composable RowScope.() -> Unit = {},
) {
    Row(
        modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(Modifier.width(28.dp).height(40.dp), contentAlignment = Alignment.Center) {
            Glyph(icon, 22, if (destructive) paper.danger else paper.muted)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Ink(title, 16, color = if (destructive) paper.danger else paper.ink, medium = true)
            Ink(subtitle, 12, color = paper.muted, maxLines = 2)
        }
        trailing()
    }
}

@Composable
private fun PaperSwitch(on: Boolean) {
    Box(
        Modifier.size(50.dp, 30.dp).clip(CircleShape).background(if (on) paper.primary else paper.mutedSurface)
            .border(0.5.dp, if (on) paper.primary else paper.divider, CircleShape).padding(3.dp),
        contentAlignment = if (on) Alignment.CenterEnd else Alignment.CenterStart,
    ) { Box(Modifier.size(24.dp).clip(CircleShape).background(paper.paper)) }
}

@Composable
internal fun AiSettingsPage(
    model: MoshuModel, draft: ScreenMemory, onDraft: (ScreenMemory) -> Unit, back: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current
    val restoring = draft.screen == ShownScreen.Ai && draft.aiProvider.isNotEmpty()
    var baseline by remember { mutableStateOf(model.state.ai) }
    var baseURL by remember { mutableStateOf(if (restoring) draft.aiBaseURL else baseline.baseURL) }
    var name by remember { mutableStateOf(if (restoring) draft.aiModel else baseline.model) }
    var key by remember { mutableStateOf(if (restoring) draft.aiKeyDraft else "") }
    var originalKey by remember { mutableStateOf("") }
    var provider by remember {
        mutableStateOf(if (restoring) Provider.all.firstOrNull { it.name == draft.aiProvider } ?: Provider.matching(baseURL) else Provider.matching(baseURL))
    }
    var advanced by remember { mutableStateOf(if (restoring) draft.aiAdvanced else provider == Provider.all.last()) }
    var obscured by remember { mutableStateOf(true) }
    var providers by remember { mutableStateOf(false) }
    var menu by remember { mutableStateOf(false) }
    var clear by remember { mutableStateOf(false) }
    var discard by remember { mutableStateOf(false) }
    var checking by remember { mutableStateOf(false) }
    var keyError by remember { mutableStateOf<String?>(null) }
    var endpointError by remember { mutableStateOf<String?>(null) }
    var modelError by remember { mutableStateOf<String?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    val dirty = baseURL != baseline.baseURL || name != baseline.model || key != originalKey
    val local = provider.url.startsWith("http://") || AiSettings(baseURL, name).local
    val close = {
        if (!checking) {
            if (dirty) discard = true else back()
        }
    }

    LaunchedEffect(baseURL, name, key, provider, advanced) {
        onDraft(draft.copy(
            screen = ShownScreen.Ai, aiBaseURL = baseURL, aiModel = name, aiKeyDraft = key,
            aiProvider = provider.name, aiAdvanced = advanced,
        ))
    }
    LaunchedEffect(Unit) {
        val saved = runCatching { model.savedSecret() }.getOrDefault("")
        if (!dirty) { key = saved; originalKey = saved }
    }
    BackHandler(onBack = close)
    fun clearErrors() {
        keyError = null; endpointError = null; modelError = null; error = null
    }

    Column(Modifier.fillMaxSize()) {
        Header("AI 阅读", back = close, trailing = {
            if (model.aiConfigured) IconControl("more_vert_rounded", "更多", tinted = false) { menu = true }
        })
        Column(
            Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp).padding(top = 20.dp, bottom = 32.dp).animateContentSize(),
        ) {
            if (model.aiConfigured) {
                val status = if (dirty) "更改尚未生效" else "已连接到 " + Provider.matching(model.state.ai.baseURL).name
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    val tone = if (dirty) paper.warning else paper.primary
                    Glyph(if (dirty) "info_outline_rounded" else "check_circle_outline", 20, tone)
                    Ink(status, 14, color = tone, medium = true, font = Typeface.System)
                }
                Gap(24)
            }
            FieldLabel("服务商")
            Gap(8)
            Row(
                Modifier.fillMaxWidth().clip(edge).background(paper.surface).border(1.dp, paper.divider, edge)
                    .testTag("ai-provider-selector").press(!checking) { focus.clearFocus(); providers = true }.padding(16.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Glyph(provider.icon, 22)
                Ink(provider.name, 16, Modifier.weight(1f), medium = true, font = Typeface.System)
                Glyph("expand_more_rounded", 22, paper.muted)
            }
            Gap(24)
            if (local) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Glyph("lan_outlined", 18, paper.muted)
                    Ink("Ollama 无需 API Key，仅支持本机 HTTP 地址。", 13, color = paper.muted, font = Typeface.System)
                }
            } else {
                FieldLabel("API Key")
                Gap(8)
                PaperInput(
                    key, { key = it; clearErrors() }, "输入你的 " + provider.name + " API Key",
                    Modifier.testTag("ai-key"), keyboard = KeyboardOptions(autoCorrectEnabled = false, keyboardType = KeyboardType.Password),
                    enabled = !checking, font = Typeface.System,
                    transform = if (obscured) PasswordVisualTransformation() else VisualTransformation.None,
                    trailing = {
                        IconControl(if (obscured) "visibility_outlined" else "visibility_off_outlined",
                            if (obscured) "显示 API Key" else "隐藏 API Key", tinted = false) { obscured = !obscured }
                    },
                )
                FieldError(keyError)
                Gap(8)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Glyph("lock_outline_rounded", 17, paper.muted)
                    Ink("API Key 加密保存在本机，仅用于向所选服务商发起请求。", 12, color = paper.muted, font = Typeface.System)
                }
            }
            Gap(24)
            FieldLabel("Model")
            Gap(8)
            PaperInput(name, { name = it; clearErrors() }, "输入模型名称", Modifier.testTag("ai-model"),
                keyboard = KeyboardOptions(autoCorrectEnabled = false), enabled = !checking, font = Typeface.System,
                trailing = { Glyph("edit_outlined", 19, paper.muted) })
            FieldError(modelError)
            Gap(16)
            Row(
                Modifier.fillMaxWidth().testTag("ai-advanced-toggle").press { advanced = !advanced }.padding(vertical = 16.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Glyph("settings_outlined", 21, paper.muted)
                Column(Modifier.weight(1f)) {
                    Ink("高级设置", 16, medium = true, font = Typeface.System)
                    Ink("Base URL", 12, color = paper.muted, font = Typeface.System)
                }
                Glyph(if (advanced) "expand_less_rounded" else "chevron_right_rounded", 22, paper.muted)
            }
            if (advanced) {
                PaperInput(
                    baseURL, { baseURL = it; provider = Provider.matching(it); clearErrors() }, "https://api.example.com/v1",
                    Modifier.testTag("ai-base-url"), keyboard = KeyboardOptions(autoCorrectEnabled = false, keyboardType = KeyboardType.Uri),
                    enabled = !checking, font = Typeface.System,
                )
                FieldError(endpointError)
            }
        }
        BottomStrip {
            Column(Modifier.weight(1f)) {
                FieldError(error)
                Primary(if (checking) "正在验证" else "验证并保存",
                    icon = if (checking) null else "verified_user_outlined", enabled = !checking) {
                    focus.clearFocus()
                    clearErrors()
                    val config = AiSettings(baseURL.trim(), name.trim())
                    if (!config.local && key.isBlank()) keyError = "请输入 API Key"
                    if (config.model.isBlank()) modelError = "请输入模型名称"
                    if (runCatching { endpoint(config.baseURL, "") }.isFailure) {
                        advanced = true
                        endpointError = if (config.baseURL.isBlank()) "请输入 Base URL" else "远程地址必须使用 HTTPS；HTTP 仅允许本机服务"
                    }
                    if (keyError == null && modelError == null && endpointError == null) {
                        checking = true
                        scope.launch {
                            try {
                                if (model.verifyAndSave(config, key)) back()
                            } catch (e: CancellationException) { throw e }
                            catch (e: ServiceStatus) {
                                when (e.code) {
                                    401, 403 -> keyError = "鉴权失败，请检查 API Key"
                                    404 -> { advanced = true; endpointError = "服务地址或模型不存在，请检查配置" }
                                    else -> error = "AI 服务返回 HTTP " + e.code
                                }
                            } catch (_: SocketTimeoutException) {
                                error = "连接超时，请检查网络或服务地址"
                            } catch (_: Exception) {
                                error = "网络连接失败，请检查网络后重试"
                            } finally { checking = false }
                        }
                    }
                }
            }
        }
    }

    if (providers) BottomSheet({ providers = false }) {
        Ink("选择服务商", 20, medium = true, font = Typeface.System)
        Gap(12)
        Column(Modifier.heightIn(max = 440.dp).verticalScroll(rememberScrollState())) {
            Provider.all.forEach { item ->
                Row(
                    Modifier.fillMaxWidth().press {
                        if (item != provider) {
                            provider = item
                            baseURL = item.url
                            name = item.model
                            key = ""
                            advanced = item == Provider.all.last()
                            clearErrors()
                        }
                        providers = false
                    }.padding(vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    Glyph(item.icon, 24, if (provider == item) paper.primary else paper.muted)
                    Column(Modifier.weight(1f)) {
                        Ink(item.name, 16, medium = true, font = Typeface.System)
                        Ink(item.model.ifEmpty { "填写任意 OpenAI 兼容端点" }, 14, color = paper.muted, font = Typeface.System)
                    }
                    if (provider == item) Glyph("check_circle", 22)
                }
            }
        }
    }
    if (menu) BottomSheet({ menu = false }) {
        SmallAction("清空配置", color = paper.danger) { menu = false; clear = true }
    }
    if (clear) Confirm(
        "清空 AI 配置？", "将移除自定义服务地址、API Key 和模型，本地学习数据会保留。", "清空",
        dismiss = { clear = false }, action = {
            clear = false
            if (model.clearAi()) {
                baseline = model.state.ai
                baseURL = baseline.baseURL; name = baseline.model
                provider = Provider.matching(baseURL)
                key = ""; originalKey = ""; advanced = false
                clearErrors()
            }
        },
    )
    if (discard) Confirm(
        "放弃未保存的更改？", "当前修改尚未验证和保存。", "放弃更改", "继续编辑",
        dismiss = { discard = false }, action = back,
    )
}

@Composable
private fun FieldLabel(label: String) = Ink(label, 15, medium = true, font = Typeface.System)

@Composable
private fun FieldError(error: String?) {
    error?.let { Ink(it, 12, Modifier.padding(horizontal = 12.dp, vertical = 6.dp), color = paper.danger, font = Typeface.System) }
}
