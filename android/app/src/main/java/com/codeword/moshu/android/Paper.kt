package com.codeword.moshu.android

import android.os.Build
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.BlurredEdgeTreatment
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.ImageShader
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.layer.GraphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties

data class Palette(
    val paper: Color, val surface: Color, val mutedSurface: Color,
    val ink: Color, val muted: Color, val subtle: Color, val divider: Color, val hairline: Color,
    val primary: Color, val primarySoft: Color, val sage: Color,
    val danger: Color, val warning: Color, val consolidating: Color,
)

internal fun consolidatingSwatch(dark: Boolean) = if (dark) Color(0xFF4A463E) else Color(0xFFC8C2B4)

private val light = Palette(
    paper = Color(0xFFF5F4ED), surface = Color(0xFFFCFBF7), mutedSurface = Color(0xFFECEAE0),
    ink = Color(0xFF1C1B18), muted = Color(0xFF6E6A61), subtle = Color(0xFF918C81),
    divider = Color(0xFFDDD9CC), hairline = Color(0x121C1B18),
    primary = Color(0xFF1B365D), primarySoft = Color(0xFFECEAE0), sage = Color(0xFF6E7F96),
    danger = Color(0xFFA63A32), warning = Color(0xFF8A6530), consolidating = consolidatingSwatch(false),
)
private val dark = Palette(
    paper = Color(0xFF151412), surface = Color(0xFF1F1E1B), mutedSurface = Color(0xFF2A2824),
    ink = Color(0xFFF2EFE6), muted = Color(0xFFACA79B), subtle = Color(0xFF7D786E),
    divider = Color(0xFF33302B), hairline = Color(0x17F2EFE6),
    primary = Color(0xFFC7D6EA), primarySoft = Color(0xFF292723), sage = Color(0xFF8A9BB0),
    danger = Color(0xFFE28B82), warning = Color(0xFFD4B483), consolidating = consolidatingSwatch(true),
)

internal fun paperPalette(darkMode: Boolean) = if (darkMode) dark else light

val LocalPaper = staticCompositionLocalOf { light }
val paper: Palette @Composable get() = LocalPaper.current
internal val darkPaper: Boolean @Composable get() = paper === dark
internal val LocalGlassBackdrop = staticCompositionLocalOf<GraphicsLayer?> { null }
val edge = RoundedCornerShape(8.dp)
private val iconFont = FontFamily(Font(R.font.material_icons))
@OptIn(ExperimentalTextApi::class)
private val chinese = FontFamily(
    Font(R.font.noto_serif_sc, weight = FontWeight.Normal, variationSettings = FontVariation.Settings(FontVariation.weight(400))),
    Font(R.font.noto_serif_sc, weight = FontWeight.Medium, variationSettings = FontVariation.Settings(FontVariation.weight(500))),
)
@OptIn(ExperimentalTextApi::class)
private val latin = FontFamily(
    Font(R.font.libre_baskerville, weight = FontWeight.Normal, variationSettings = FontVariation.Settings(FontVariation.weight(400))),
    Font(R.font.libre_baskerville, weight = FontWeight.Medium, variationSettings = FontVariation.Settings(FontVariation.weight(500))),
)

@Composable
fun PaperTheme(darkMode: Boolean, content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalPaper provides paperPalette(darkMode), content = content)
}

@Composable
internal fun PaperBackdrop(modifier: Modifier = Modifier) {
    val resources = LocalContext.current.resources
    val grain = remember(resources) {
        ShaderBrush(ImageShader(ImageBitmap.imageResource(resources, R.drawable.paper_grain), TileMode.Repeated, TileMode.Repeated))
    }
    val opacity = if (darkPaper) 0.05f else 0.14f
    Canvas(modifier.background(paper.paper)) {
        drawRect(grain, alpha = opacity, blendMode = BlendMode.Multiply)
    }
}

/** The captured page is a sibling, never an ancestor that records this surface back into itself. */
@Composable
internal fun LiquidGlassSurface(shape: Shape, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    val backdrop = LocalGlassBackdrop.current
    val dark = darkPaper
    // Only the blur draw block observes this position. Equal placements leave it unchanged.
    val origin = remember { mutableStateOf<Offset?>(null) }
    val sheen = remember(dark) {
        Brush.verticalGradient(if (dark) listOf(Color(0xA62A2824), Color(0x881A1917))
            else listOf(Color(0xB8FCFBF7), Color(0x90F5F4ED)))
    }
    val rim = remember(dark) {
        Brush.verticalGradient(if (dark) listOf(Color.White.copy(alpha = 0.26f), Color.White.copy(alpha = 0.06f), Color.White.copy(alpha = 0.14f))
            else listOf(Color.White.copy(alpha = 0.88f), Color(0x221C1B18), Color.White.copy(alpha = 0.45f)))
    }
    Box(
        modifier.shadow(10.dp, shape, ambientColor = Color(0x181C1B18), spotColor = Color(0x1F1C1B18))
            .clip(shape).border(1.dp, rim, shape)
            .onGloballyPositioned { origin.value = it.positionInRoot() },
        contentAlignment = Alignment.Center,
    ) {
        if (Build.VERSION.SDK_INT >= 31 && backdrop != null) {
            // Supply the blur kernel with pixels beyond the visible shape so the rim
            // doesn't sample a transparent edge. Only the outer glass clips the result.
            Box(Modifier.matchParentSize()
                .layoutWithGlassBleed()
                .blur(20.dp, BlurredEdgeTreatment.Unbounded)
                .drawBehind {
                    val position = origin.value ?: return@drawBehind
                    val bleed = glassBleed.toPx()
                    translate(-position.x + bleed, -position.y + bleed) { drawLayer(backdrop) }
                })
            Box(Modifier.matchParentSize().background(sheen))
        } else {
            Box(Modifier.matchParentSize().background(paper.surface.copy(alpha = 0.92f)))
        }
        content()
    }
}

private val glassBleed = 24.dp
private fun Modifier.layoutWithGlassBleed() = layout { measurable, constraints ->
    val bleed = glassBleed.roundToPx()
    // This is a decor-only matchParentSize child. An unconstrained axis has no
    // intrinsic size to fill, so use its minimum instead of the infinity sentinel.
    val width = if (constraints.hasBoundedWidth) constraints.maxWidth else constraints.minWidth
    val height = if (constraints.hasBoundedHeight) constraints.maxHeight else constraints.minHeight
    val paddedWidth = width + 2 * bleed
    val paddedHeight = height + 2 * bleed
    val layer = measurable.measure(Constraints.fitPrioritizingWidth(
        minWidth = paddedWidth, maxWidth = paddedWidth,
        minHeight = paddedHeight, maxHeight = paddedHeight,
    ))
    layout(width, height) { layer.place(-bleed, -bleed) }
}

internal enum class Typeface { Paper, English, System, Icon }

internal fun paperTextStyle(
    size: Int, color: Color, medium: Boolean = false, font: Typeface = Typeface.Paper,
    align: TextAlign = TextAlign.Start, lineHeight: Int = (size * 1.38).toInt(),
) = TextStyle(
    color = color, fontSize = size.sp, lineHeight = lineHeight.sp,
    fontFamily = when (font) {
        Typeface.Paper -> chinese
        Typeface.English -> latin
        Typeface.System -> FontFamily.SansSerif
        Typeface.Icon -> iconFont
    },
    fontWeight = if (medium) FontWeight.Medium else FontWeight.Normal,
    textAlign = align,
    platformStyle = PlatformTextStyle(includeFontPadding = false),
)

@Composable
internal fun Ink(
    text: String, size: Int = 16, modifier: Modifier = Modifier, color: Color = paper.ink,
    medium: Boolean = false, font: Typeface = Typeface.Paper, align: TextAlign = TextAlign.Start,
    maxLines: Int = Int.MAX_VALUE, lineHeight: Int = (size * 1.38).toInt(),
) {
    BasicText(text, modifier, style = paperTextStyle(size, color, medium, font, align, lineHeight),
        maxLines = maxLines, overflow = TextOverflow.Ellipsis)
}

@Composable
internal fun Glyph(name: String, size: Int = 24, color: Color = paper.primary) {
    val symbol = iconGlyphs[name] ?: iconGlyphs.getValue("chevron_right_rounded")
    Box(Modifier.size(size.dp), contentAlignment = Alignment.Center) {
        Ink(String(Character.toChars(symbol)), size, Modifier.clearAndSetSemantics {},
            color = color, font = Typeface.Icon, lineHeight = size)
    }
}

internal fun Modifier.press(enabled: Boolean = true, role: Role = Role.Button, action: () -> Unit): Modifier = composed {
    val interactions = remember { MutableInteractionSource() }
    val pressed by interactions.collectIsPressedAsState()
    val opacity by animateFloatAsState(if (pressed) 0.84f else 1f, label = "press")
    alpha(opacity).clickable(
        interactionSource = interactions, indication = null, enabled = enabled, role = role, onClick = action,
    )
}

@Composable
internal fun IconControl(
    icon: String, label: String, modifier: Modifier = Modifier, size: Dp = 44.dp,
    glyphSize: Int = 22, tinted: Boolean = true, glyphColor: Color = paper.primary,
    enabled: Boolean = true, action: () -> Unit,
) {
    Box(
        modifier.size(size).clip(edge).background(if (tinted) paper.mutedSurface else Color.Transparent)
            .semantics { contentDescription = label }.press(enabled, action = action),
        contentAlignment = Alignment.Center,
    ) { Glyph(icon, glyphSize, if (enabled) glyphColor else paper.muted) }
}

@Composable
internal fun Primary(
    label: String, modifier: Modifier = Modifier, icon: String? = null, enabled: Boolean = true,
    action: () -> Unit,
) {
    val foreground = if (enabled) paper.paper else paper.muted
    Row(
        modifier.fillMaxWidth().heightIn(min = 50.dp).clip(edge)
            .background(if (enabled) paper.primary else paper.mutedSurface).press(enabled, action = action)
            .padding(horizontal = 12.dp, vertical = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) Glyph(icon, 19, foreground)
        Ink(label, 16, color = foreground, medium = true, font = Typeface.System, align = TextAlign.Center)
    }
}

@Composable
internal fun Section(text: String, modifier: Modifier = Modifier) =
    Ink(text, 17, modifier.semantics { heading() }, medium = true)

@Composable
internal fun PaperCard(
    modifier: Modifier = Modifier, padding: Dp = 20.dp,
    spacing: Dp = 0.dp, content: @Composable ColumnScope.() -> Unit,
) {
    Column(
        modifier.fillMaxWidth().letterpress(RoundedCornerShape(12.dp)).padding(padding),
        verticalArrangement = Arrangement.spacedBy(spacing), content = content,
    )
}

@Composable
internal fun Modifier.letterpress(
    shape: Shape, fill: Color = paper.surface, borderColor: Color = paper.hairline, borderWidth: Dp = 0.5.dp,
): Modifier {
    val highlight = Color.White.copy(alpha = if (darkPaper) 0.07f else 0.65f)
    return shadow(3.dp, shape, ambientColor = Color(0x121C1B18), spotColor = Color(0x121C1B18))
        .clip(shape).background(fill).border(borderWidth, borderColor, shape)
        .drawBehind {
            val band = 2.dp.toPx()
            drawRect(Brush.verticalGradient(listOf(highlight, Color.Transparent), 0f, band),
                size = Size(size.width, band))
        }
}

@Composable internal fun Gap(size: Int) = Spacer(Modifier.height(size.dp))
@Composable internal fun Rule(modifier: Modifier = Modifier) =
    Spacer(modifier.fillMaxWidth().height(0.5.dp).background(paper.divider))

@Composable
internal fun Header(
    title: String, back: (() -> Unit)? = null, close: Boolean = false,
    trailing: (@Composable () -> Unit)? = null,
) {
    Row(
        Modifier.fillMaxWidth().padding(start = if (back == null) 24.dp else 12.dp, end = 24.dp, top = 12.dp, bottom = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (back != null) IconControl(
            if (close) "close_rounded" else "arrow_back_ios_new_rounded",
            if (close) "关闭" else "返回", tinted = false, action = back,
        )
        if (back != null) Spacer(Modifier.width(8.dp))
        Ink(title, if (back == null) 30 else 22, Modifier.weight(1f).semantics { heading() }, medium = true)
        if (trailing != null) trailing() else if (back == null) Ink("墨书", 13, color = paper.muted)
    }
}

@Composable
internal fun TabPage(
    title: String, scroll: androidx.compose.foundation.ScrollState = rememberScrollState(),
    content: @Composable ColumnScope.() -> Unit,
) {
    val hairline by animateFloatAsState(if (scroll.value > 8) 1f else 0f, label = "header hairline")
    Column(Modifier.fillMaxSize()) {
        Header(title)
        Rule(Modifier.alpha(hairline))
        Column(
            Modifier.fillMaxWidth().weight(1f).verticalScroll(scroll).navigationBarsPadding()
                .padding(horizontal = 24.dp).padding(top = 16.dp, bottom = 108.dp),
            content = content,
        )
    }
}

@Composable
internal fun SoftTag(text: String, modifier: Modifier = Modifier) {
    Ink(text, 12, modifier.clip(CircleShape).background(paper.mutedSurface)
        .border(0.5.dp, paper.hairline, CircleShape).padding(horizontal = 8.dp, vertical = 4.dp),
        color = paper.primary, medium = true, font = Typeface.System)
}

@Composable
internal fun PaperInput(
    value: String, update: (String) -> Unit, hint: String, modifier: Modifier = Modifier,
    keyboard: KeyboardOptions = KeyboardOptions.Default, actions: KeyboardActions = KeyboardActions.Default,
    transform: VisualTransformation = VisualTransformation.None, leading: String? = null,
    trailing: (@Composable () -> Unit)? = null, font: Typeface = Typeface.Paper, enabled: Boolean = true,
) {
    BasicTextField(
        value = value, onValueChange = update, enabled = enabled,
        modifier = modifier.fillMaxWidth(),
        singleLine = true, textStyle = paperTextStyle(16, paper.ink, font = font),
        keyboardOptions = keyboard, keyboardActions = actions, visualTransformation = transform,
        cursorBrush = SolidColor(paper.primary),
        decorationBox = { field ->
            Row(
                Modifier.fillMaxWidth().heightIn(min = 54.dp).clip(edge).background(paper.surface)
                    .border(0.8.dp, paper.divider, edge).padding(horizontal = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                if (leading != null) Glyph(leading, 20, paper.muted)
                Box(Modifier.weight(1f)) {
                    if (value.isEmpty()) Ink(hint, 16, color = paper.muted, font = font, maxLines = 1)
                    field()
                }
                if (trailing != null) trailing()
            }
        },
    )
}

@Composable
internal fun SmallAction(text: String, modifier: Modifier = Modifier, color: Color = paper.primary, onClick: () -> Unit) {
    Box(modifier.heightIn(min = 44.dp).press(action = onClick).padding(horizontal = 6.dp), contentAlignment = Alignment.Center) {
        Ink(text, 14, color = color, medium = true)
    }
}

@Composable
internal fun Confirm(
    title: String, message: String, confirm: String, cancel: String = "取消",
    destructive: Boolean = true, dismiss: () -> Unit, action: () -> Unit,
) {
    Dialog(onDismissRequest = dismiss) {
        PaperCard(spacing = 12.dp) {
            Section(title)
            Ink(message, 14, color = paper.muted)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                SmallAction(cancel, onClick = dismiss)
                SmallAction(confirm, color = if (destructive) paper.danger else paper.primary, onClick = action)
            }
        }
    }
}

@Composable
internal fun BottomSheet(dismiss: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    Dialog(dismiss, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
            Box(Modifier.fillMaxSize().clickable(
                interactionSource = null, indication = null, onClick = dismiss,
            ).semantics { contentDescription = "关闭面板" })
            Column(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(topStart = 16.dp, topEnd = 16.dp))
                    .background(paper.surface).navigationBarsPadding().padding(horizontal = 20.dp, vertical = 12.dp),
                horizontalAlignment = Alignment.Start,
            ) {
                Box(Modifier.align(Alignment.CenterHorizontally).size(34.dp, 4.dp)
                    .clip(RoundedCornerShape(2.dp)).background(paper.divider))
                Gap(14)
                content()
            }
        }
    }
}

@Composable
internal fun EmptyHint(icon: String, message: String, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth().padding(vertical = 24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Glyph(icon, 30, paper.muted)
        Gap(10)
        Ink(message, 15, align = TextAlign.Center, color = paper.muted)
    }
}

@Composable
internal fun BottomStrip(content: @Composable RowScope.() -> Unit) {
    LiquidGlassSurface(RoundedCornerShape(22.dp), Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 6.dp)) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically, content = content,
        )
    }
}

@Composable
internal fun TabSymbol(tab: Tab, color: Color, filled: Boolean) {
    if (filled || tab == Tab.Settings) {
        val icon = when (tab) {
            Tab.Learn -> "menu_book"
            Tab.Reading -> "article"
            Tab.Statistics -> "insert_chart"
            Tab.Books -> "library_books"
            Tab.Settings -> if (filled) "settings" else "settings_outlined"
        }
        Glyph(icon, 26, color)
        return
    }
    Canvas(Modifier.size(26.dp)) {
        scale(size.width / 24f, size.height / 24f, pivot = androidx.compose.ui.geometry.Offset.Zero) {
            val path = Path()
            fun line(x: Float, y: Float, x2: Float, y2: Float) {
                path.moveTo(x, y)
                path.lineTo(x2, y2)
            }
            when (tab) {
                Tab.Learn -> {
                    path.moveTo(12f, 5f); path.cubicTo(8f, 2f, 4f, 2.5f, 1.5f, 5f)
                    path.lineTo(1.5f, 20f); path.cubicTo(5f, 17f, 9f, 17.5f, 12f, 20f)
                    path.cubicTo(16f, 17.5f, 20f, 17f, 22.5f, 20f); path.lineTo(22.5f, 5f)
                    path.cubicTo(19f, 2.5f, 16f, 2f, 12f, 5f); path.lineTo(12f, 20f)
                }
                Tab.Reading -> {
                    path.moveTo(5f, 2f); path.lineTo(14f, 2f); path.lineTo(21f, 9f)
                    path.lineTo(21f, 22f); path.lineTo(5f, 22f); path.close()
                    path.moveTo(14f, 2f); path.lineTo(14f, 9f); path.lineTo(21f, 9f)
                    line(8f, 13f, 17.5f, 13f); line(8f, 17f, 17.5f, 17f)
                }
                Tab.Statistics -> {
                    path.moveTo(1.5f, 21f); path.lineTo(1.5f, 12f); path.lineTo(6f, 12f); path.lineTo(6f, 21f)
                    path.moveTo(9.7f, 21f); path.lineTo(9.7f, 7f); path.lineTo(14.3f, 7f); path.lineTo(14.3f, 21f)
                    path.moveTo(18f, 21f); path.lineTo(18f, 2.5f); path.lineTo(22.5f, 2.5f); path.lineTo(22.5f, 21f)
                }
                Tab.Books -> {
                    path.moveTo(1.5f, 21f); path.lineTo(1.5f, 5f); path.lineTo(7f, 5f); path.lineTo(7f, 21f); path.close()
                    path.moveTo(7f, 21f); path.lineTo(7f, 2.5f); path.lineTo(13f, 2.5f); path.lineTo(13f, 21f); path.close()
                    path.moveTo(14f, 5f); path.lineTo(19f, 3.5f); path.lineTo(23f, 19.5f); path.lineTo(18f, 21f); path.close()
                    line(1.5f, 16f, 7f, 16f); line(7f, 16f, 13f, 16f)
                }
                Tab.Settings -> Unit
            }
            drawPath(path, color, style = Stroke(1.65f, cap = StrokeCap.Round, join = StrokeJoin.Round))
        }
    }
}
