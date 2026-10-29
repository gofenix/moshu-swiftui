import SwiftUI
import CoreText

// Values copied from packages/lib_ui/lib/src/{tokens,theme}.dart.
enum Theme {
    static func color(_ light: UInt32, _ dark: UInt32? = nil, alpha: Double = 1, darkAlpha: Double? = nil) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark ?? light : light
            return UIColor(red: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: traits.userInterfaceStyle == .dark ? darkAlpha ?? alpha : alpha)
        })
    }
    static let paper = color(0xF4F0E7, 0x181714)
    static let surface = color(0xFBF9F3, 0x22201C)
    static let mutedSurface = color(0xEEE8DC, 0x2D2A25)
    static let ink = color(0x20211E, 0xF2EDE3)
    static let muted = color(0x77746C, 0xB8B0A2)
    static let subtle = color(0xA39D91, 0x857E72)
    static let divider = color(0xD8D0C2, 0x484238)
    static let primary = color(0x806A46)
    static let accent = primary
    static let section = color(0x806A46, 0xD8C39E)
    static let onPrimaryContainer = color(0x604D31, 0xF2E4CB)
    static let primarySoft = color(0xEEE6D8, 0x59492F)
    static let sage = color(0x60766A, 0xA2B5A8)
    static let success = color(0x16A34A)
    static let danger = color(0xB95745, 0xE08A7A)
    static let warning = color(0xC28A2C)
    static let target = color(0xF2D96B)
    static let sageSoft = color(0xE5ECE1, 0x3A4636)
    static let familiar = color(0x526E65, 0xA2B5A8)
    static let recognized = color(0x10B981)
    static let vague = color(0xD97706)
    static let canvas = LinearGradient(colors: [color(0xF9F6EF, 0x181714), color(0xF1EBDD, 0x181714)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let card = LinearGradient(colors: [color(0xFFFDF8, 0x26231E), color(0xF8F3E9, 0x1F1D19)], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let bronze = LinearGradient(colors: [color(0x967E55), color(0x735E3D)], startPoint: .top, endPoint: .bottom)
    static func serif(_ size: CGFloat, bold: Bool = true) -> Font { .custom(bold ? "LibreBaskerville-Bold" : "LibreBaskerville-Regular", size: size) }
    static func paperFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        Font(paperUIFont(size, weight: weight))
    }
    static func paperUIFont(_ size: CGFloat, weight: Font.Weight = .regular) -> UIFont {
        // Select the variable font's real wght axis instead of synthesizing bold
        // from its ExtraLight PostScript name. Small copy stays at least Regular.
        let baseWeight: Double = size >= 28 ? 200 : 400
        let axisWeight = weight == .bold ? 700.0 : weight == .semibold ? 600.0 : weight == .medium ? 500.0 : baseWeight
        let descriptor = UIFontDescriptor(name: "NotoSerifSC-ExtraLight", size: size)
            .addingAttributes([UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [NSNumber(value: 0x77676874): NSNumber(value: axisWeight)]])
        return UIFontMetrics(forTextStyle: .body).scaledFont(for: UIFont(descriptor: descriptor, size: size))
    }
    static func fittedSize(_ text: String, base: CGFloat = 56, reference: Int = 10) -> CGFloat {
        text.count <= reference ? base : max(18, base * CGFloat(reference) / CGFloat(text.count))
    }
}

// Screen width without the iOS 26 deprecated UIScreen.main.
enum Screen {
    @MainActor static var width: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.screen.bounds.width ?? 393
    }
}

// The same static fibers are visible on the backdrop and the frosted paper.
// Keep this deterministic: no animated/procedural grain or per-frame random work.
struct PaperFibers: View {
    var opacity: Double = 0.64
    var body: some View {
        Image("PaperGrain").resizable(resizingMode: .tile)
            .saturation(0).colorMultiply(Color(white: 0.5)).contrast(2.2).brightness(0.5)
            .blendMode(.multiply).opacity(opacity)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// One static backdrop per navigation level; the lower landscape stays fixed.
struct PaperBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                Theme.canvas
                if contrast != .increased {
                    PaperFibers(opacity: scheme == .dark ? 0.14 : 0.7)
                    RadialGradient(colors: [.clear, Theme.color(0x655D4F, 0x000000).opacity(scheme == .dark ? 0.14 : 0.04)], center: .center, startRadius: geometry.size.width * 0.3, endRadius: geometry.size.height * 0.7)
                    Image("InkMountains").resizable()
                        .frame(width: geometry.size.width, height: min(geometry.size.height * 0.42, geometry.size.width * 0.86))
                        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white, location: 0.22), .init(color: .white, location: 1)], startPoint: .top, endPoint: .bottom))
                        .opacity(scheme == .dark ? 0.14 : 0.72).accessibilityHidden(true)
                }
            }.frame(width: geometry.size.width, height: geometry.size.height)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

// The 80pt row excludes the home indicator. Only its background extends beneath it.
struct BottomChrome<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    var body: some View {
        GeometryReader { geometry in
            content.padding(.bottom, geometry.safeAreaInsets.bottom)
                .chromeSurface(in: Rectangle(), tintOpacity: 0.035)
        }.frame(height: 80)
    }
}

// Content layer stays paper: no material, so a card never reads as a second
// sheet of glass floating over the page. Depth is one soft shadow plus a
// hairline edge, which is what a printed card on paper actually looks like.
struct PaperSurface: View {
    var cornerRadius: CGFloat = 20
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.displayScale) private var displayScale
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius) }
    var body: some View {
        ZStack {
            shape.fill(Theme.card)
            PaperFibers(opacity: scheme == .dark ? 0.1 : 0.42).clipShape(shape)
                .opacity(contrast == .increased ? 0 : 1)
            LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.02 : 0.1), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
                .clipShape(shape)
        }
        .overlay(shape.strokeBorder(contrast == .increased ? Theme.ink.opacity(0.55) : Theme.divider.opacity(scheme == .dark ? 1 : 0.7), lineWidth: 1 / displayScale))
        .shadow(color: Theme.color(0x584A36, 0x000000).opacity(scheme == .dark ? 0.22 : 0.07), radius: 12, x: 0, y: 6)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// Chrome alone uses glass; the original paper content and five-tab layout stay intact.
// One container at each navigation level batches its coexisting glass surfaces.
private struct GlassChromeGroup: ViewModifier {
    func body(content: Content) -> some View {
        GlassEffectContainer(spacing: 0) { content }
    }
}

private struct ChromeSurface<S: Shape>: ViewModifier {
    let shape: S
    var interactive = false
    var tintOpacity = 0.08
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        if !reduceTransparency, contrast != .increased {
            content.glassEffect(.regular.tint(Theme.primary.opacity(tintOpacity)).interactive(interactive), in: shape)
        } else {
            content.background(Theme.surface, in: shape)
                .overlay(shape.stroke(contrast == .increased ? Theme.ink.opacity(0.55) : Theme.divider, lineWidth: 0.8))
        }
    }
}

extension View {
    func glassChromeGroup() -> some View { modifier(GlassChromeGroup()) }
    func chromeSurface<S: Shape>(in shape: S, interactive: Bool = false, tintOpacity: Double = 0.08) -> some View {
        modifier(ChromeSurface(shape: shape, interactive: interactive, tintOpacity: tintOpacity))
    }
}

// Motion follows one grammar: content moves along the page, chrome settles in place.
// Every value here is small on purpose — paper does not bounce.
enum Motion {
    // Crisp interactive springs — paper turns, it does not dissolve.
    static let swap = Animation.spring(response: 0.36, dampingFraction: 0.88)
    static let reveal = Animation.spring(response: 0.36, dampingFraction: 0.88)
    static let pageTurn = Animation.spring(response: 0.36, dampingFraction: 0.88)
    static let pageReturn = Animation.spring(response: 0.32, dampingFraction: 0.92)
    static let selection = Animation.easeOut(duration: 0.18)
    static let chrome = Animation.easeOut(duration: 0.22)
}

extension AnyTransition {
    /// Next question rises from below while the answered one lifts away —
    /// the same direction as a forward page turn, so choice and swipe agree.
    static var paperForward: AnyTransition {
        .asymmetric(insertion: .offset(y: 26).combined(with: .opacity),
                    removal: .offset(y: -18).combined(with: .opacity))
    }
    /// Wrong-answer correction is the same sheet deepening, not a new screen.
    static var paperReveal: AnyTransition {
        .asymmetric(insertion: .scale(scale: 0.985).combined(with: .opacity), removal: .opacity)
    }
}

struct ReplicaPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.98 : 1).opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct PaperCard<Content: View>: View {
    var padding: CGFloat = 20
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(padding + 0.8).frame(maxWidth: .infinity, alignment: .leading)
            .background { PaperSurface() }
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(verbatim: text).font(Theme.paperFont(17)).tracking(0.4).foregroundStyle(Theme.ink).frame(minHeight: 22, alignment: .leading) }
}

struct PrimaryButton: View {
    let title: String
    var icon: String? = nil
    var height: CGFloat = 50
    var enabled = true
    var color: Color = Theme.color(0x282A27, 0x45443E)
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { MIcon(name: icon, size: 19) }
                Text(verbatim: title).font(Theme.paperFont(16, weight: .semibold)).tracking(-0.16)
            }.foregroundStyle(enabled ? Color.white : Theme.subtle).frame(maxWidth: .infinity).frame(minHeight: height)
                .background(enabled ? color : Theme.mutedSurface)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(enabled ? Theme.color(0xE8DBC4).opacity(0.44) : Theme.divider, lineWidth: 0.8))
                .shadow(color: enabled ? Theme.color(0x3A2E1E).opacity(0.06) : .clear, radius: 4, x: 0, y: 3)
        }.buttonStyle(ReplicaPressStyle()).disabled(!enabled)
    }
}

struct GlassIconButton: View {
    let icon: String
    let label: String
    var size: CGFloat = 20
    var color: Color = Theme.primary
    var action: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        Group {
            if !reduceTransparency, contrast != .increased {
                Button(action: action) { MIcon(name: icon, size: size).foregroundStyle(color).frame(width: 30, height: 30) }
                    .buttonStyle(.glass).buttonBorderShape(.circle).buttonSizing(.flexible).controlSize(.regular)
                    .frame(width: 44, height: 44)
            } else {
                Button(action: action) {
                    MIcon(name: icon, size: size).foregroundStyle(color).frame(width: 44, height: 44)
                        .chromeSurface(in: Circle())
                }.buttonStyle(ReplicaPressStyle())
            }
        }.accessibilityLabel(label)
    }
}

struct PageHeader: View {
    let title: String
    @Environment(\.colorSchemeContrast) private var contrast
    var leading: String? = nil
    var leadingLabel = "返回"
    var action: (() -> Void)? = nil
    var body: some View {
        GeometryReader { geometry in
            header.padding(.top, geometry.safeAreaInsets.top)
                .offset(y: -geometry.safeAreaInsets.top)
        }.frame(height: 52)
    }
    private var header: some View {
        ZStack {
            Text(verbatim: title).font(Theme.paperFont(20)).foregroundStyle(Theme.ink).accessibilityIdentifier("page-title").accessibilityAddTraits(.isHeader)
            HStack {
                if let leading { Button { action?() } label: { MIcon(name: leading, size: 23).foregroundStyle(Theme.primary).frame(width: 48, height: 48) }.accessibilityLabel(leadingLabel) }
                Spacer()
            }.padding(.horizontal, 4)
        }.frame(height: 52).overlay(alignment: .bottom) {
            if contrast == .increased { Rectangle().fill(Theme.divider).frame(height: 0.8) }
        }
    }
}

struct TabPage<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                PageHeader(title: title)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { content }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.top, 16)
                        .padding(.bottom, 80 + geometry.safeAreaInsets.bottom + 24)
                }.scrollDismissesKeyboard(.interactively)
            }
        }
    }
}

struct SoftTag: View {
    let text: String
    var color: Color = Theme.primary
    var body: some View {
        Text(verbatim: text).font(.system(size: 13, weight: .semibold)).tracking(0.3).frame(minHeight: 19).foregroundStyle(color).padding(.horizontal, 12).padding(.vertical, 4)
            .background(color.opacity(0.15), in: Capsule())
    }
}

private struct FlexWeight: LayoutValueKey { static let defaultValue: CGFloat = 0 }
extension View { func flutterFlex(_ weight: CGFloat) -> some View { layoutValue(key: FlexWeight.self, value: weight) } }
struct FlutterColumn: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let weights = subviews.map { $0[FlexWeight.self] }
        let natural = subviews.map { $0.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height }
        let fixed = subviews.indices.reduce(CGFloat.zero) { $0 + (weights[$1] == 0 ? natural[$1] : 0) }
        let total = weights.reduce(0, +)
        var y = bounds.minY
        for i in subviews.indices {
            let height = weights[i] == 0 ? natural[i] : max(0, bounds.height - fixed) * weights[i] / max(1, total)
            subviews[i].place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: height))
            y += height
        }
    }
}

extension View {
    func paperScreen() -> some View { scrollContentBackground(.hidden).background(Theme.canvas) }
    func paperCard() -> some View { modifier(PaperCardModifier()) }
}
private struct PaperCardModifier: ViewModifier {
    func body(content: Content) -> some View { PaperCard { content } }
}

struct OutlineButton: View {
    let title: String
    var icon: String? = nil
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { if let icon { MIcon(name: icon, size: 18) }; Text(verbatim: title).font(.system(size: 14, weight: .medium)) }
                .foregroundStyle(Theme.primary).padding(.horizontal, 16).frame(minHeight: 44)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.divider, lineWidth: 0.8))
        }.buttonStyle(ReplicaPressStyle())
    }
}
struct EmptyHint: View {
    let icon: String
    let message: String
    var body: some View { VStack(spacing: 16) { MIcon(name: icon, size: 32).foregroundStyle(Theme.subtle); Text(verbatim: message).font(.system(size: 14)).foregroundStyle(Theme.muted).multilineTextAlignment(.center) }.padding(24).frame(maxWidth: .infinity, minHeight: 180) }
}
struct WordWrap: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { arrange(proposal.width ?? 360, subviews).size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let layout = arrange(bounds.width, subviews)
        for (view, point) in zip(subviews, layout.points) { view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified) }
    }
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, points: [CGPoint] = []
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { x = 0; y += row + spacing; row = 0 }
            points.append(CGPoint(x: x, y: y)); x += size.width + spacing; row = max(row, size.height)
        }
        return (CGSize(width: width, height: y + row), points)
    }
}
struct FloatingBar<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View { content.padding(8).chromeSurface(in: RoundedRectangle(cornerRadius: 24)).padding(.horizontal, 24).padding(.vertical, 8) }
}
