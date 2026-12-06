import SwiftUI
import CoreText

// Kami-inspired semantic tokens, shared by all five screens.
enum Theme {
    static func color(_ light: UInt32, _ dark: UInt32? = nil, alpha: Double = 1, darkAlpha: Double? = nil) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark ?? light : light
            return UIColor(red: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: traits.userInterfaceStyle == .dark ? darkAlpha ?? alpha : alpha)
        })
    }
    static let paper = color(0xF5F4ED, 0x141413)
    static let surface = color(0xFAF9F5, 0x242422)
    static let mutedSurface = color(0xE8E6DC, 0x30302E)
    static let ink = color(0x141413, 0xF5F4ED)
    static let muted = color(0x6B6A64, 0xBCBBB3)
    static let subtle = color(0x706F68, 0xABA99F)
    static let divider = color(0xD8D6CC, 0x484842)
    static let primary = color(0x1B365D, 0xA5BEDD)
    static let primarySoft = color(0xE4ECF5, 0x25364B)
    static let sage = color(0x5C7595, 0x8EA7C7)
    static let danger = color(0xB53333, 0xF0A39A)
    static let warning = color(0x815D2C, 0xD7BB91)
    static func serif(_ size: CGFloat, bold: Bool = true) -> Font {
        .custom(bold ? "Charter-Bold" : "Charter", size: size, relativeTo: .body)
    }
    static func paperFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        Font(paperUIFont(size, weight: weight))
    }
    static func paperUIFont(_ size: CGFloat, weight: Font.Weight = .regular) -> UIFont {
        // Real variable weights: quiet regular body and medium headings.
        let axisWeight = weight == .regular || weight == .light ? 400.0 : 500.0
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

struct PaperSurface: View {
    var tint: Color = .clear
    private let shape = RoundedRectangle(cornerRadius: 8)
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        shape.fill(Theme.surface)
            .overlay { if contrast == .increased { shape.strokeBorder(Theme.ink, lineWidth: 1) } }
            .overlay { shape.fill(tint) }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

// Keep call sites shared; the new chrome is opaque ink and paper.
private struct ChromeSurface<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        content.background(Theme.mutedSurface, in: shape)
            .overlay { if contrast == .increased { shape.stroke(Theme.ink, lineWidth: 1) } }
    }
}
extension View {
    func chromeSurface<S: Shape>(in shape: S) -> some View {
        modifier(ChromeSurface(shape: shape))
    }
}

// Motion follows one grammar: content moves along the page, chrome settles in place.
// Every value here is small on purpose — paper does not bounce.
enum Motion {
    // Crisp interactive springs — paper turns, it does not dissolve.
    static let swap = Animation.spring(response: 0.36, dampingFraction: 0.88)
    static let pageReturn = Animation.spring(response: 0.32, dampingFraction: 0.92)
    static let selection = Animation.easeOut(duration: 0.18)
    static let chrome = Animation.easeOut(duration: 0.16)
    static let press = Animation.easeOut(duration: 0.12)
}

struct ReplicaPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1).opacity(configuration.isPressed ? 0.92 : 1)
            .animation(reduceMotion ? nil : Motion.press, value: configuration.isPressed)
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

extension PaperCard {
    init<Row: View>(padding: CGFloat = 20, spacing: CGFloat, alignment: HorizontalAlignment = .center,
                    @ViewBuilder content: () -> Row) where Content == VStack<Row> {
        self.init(padding: padding) { VStack(alignment: alignment, spacing: spacing, content: content) }
    }
}

struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { paperText(text, 17, weight: .medium).foregroundStyle(Theme.ink).frame(minHeight: 22, alignment: .leading) }
}

struct PrimaryButton: View {
    let title: String
    var icon: String? = nil
    var height: CGFloat = 50
    var enabled = true
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { symbol(icon, size: 19) }
                Text(verbatim: title).font(.system(size: 16, weight: .medium))
            }.foregroundStyle(enabled ? Theme.paper : Theme.muted).frame(maxWidth: .infinity).frame(minHeight: height)
                .padding(.vertical, 4)
                .background(enabled ? Theme.primary : Theme.mutedSurface, in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(ReplicaPressStyle()).disabled(!enabled)
    }
}

struct GlassIconButton: View {
    let icon: String
    let label: String
    var size: CGFloat = 20
    var color: Color = Theme.primary
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            symbol(icon, size: size).foregroundStyle(color).frame(width: 44, height: 44)
                .background(Theme.mutedSurface, in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(ReplicaPressStyle()).accessibilityLabel(label)
    }
}

struct PageHeader: View {
    let title: String
    var leading: String? = nil
    var leadingLabel = "返回"
    var action: (() -> Void)? = nil
    var body: some View {
        HStack(spacing: 8) {
            if let leading {
                Button { action?() } label: {
                    symbol(leading, size: 22).foregroundStyle(Theme.primary).frame(width: 44, height: 44)
                }.buttonStyle(ReplicaPressStyle()).accessibilityLabel(leadingLabel)
            }
            paperText(title, leading == nil ? 30 : 22, weight: .medium)
                .foregroundStyle(Theme.ink).accessibilityIdentifier("page-title").accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if leading == nil { paperText("墨书", 13).foregroundStyle(Theme.muted).accessibilityHidden(true) }
        }.padding(.horizontal, leading == nil ? 24 : 12).padding(.top, 12).padding(.bottom, 16)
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
                        .padding(.bottom, 32 + geometry.safeAreaInsets.bottom)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
    }
}

struct SoftTag: View {
    let text: String
    var body: some View {
        Text(verbatim: text).font(.system(size: 12, weight: .medium)).frame(minHeight: 19).foregroundStyle(Theme.primary).padding(.horizontal, 8).padding(.vertical, 4)
            .background(Theme.primarySoft, in: RoundedRectangle(cornerRadius: 4))
    }
}

struct EmptyHint: View {
    let icon: String
    let message: String
    var body: some View { VStack(spacing: 16) { symbol(icon, size: 32).foregroundStyle(Theme.subtle); Text(verbatim: message).font(.system(size: 14)).foregroundStyle(Theme.muted).multilineTextAlignment(.center) }.padding(24).frame(maxWidth: .infinity, minHeight: 180) }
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
    var body: some View { content.padding(8).chromeSurface(in: RoundedRectangle(cornerRadius: 8)).padding(.horizontal, 24).padding(.vertical, 8) }
}

func symbol(_ name: String, size: CGFloat = 24) -> some View {
    Image(systemName: name).font(.system(size: size)).frame(width: size, height: size).accessibilityHidden(true)
}

func paperText(_ text: String, _ size: CGFloat, weight: Font.Weight = .regular) -> Text {
    Text(verbatim: text).font(Theme.paperFont(size, weight: weight))
}

extension View {
    func paperOutline(_ radius: CGFloat = 8, width: CGFloat = 0.8) -> some View {
        overlay(RoundedRectangle(cornerRadius: radius).stroke(Theme.divider, lineWidth: width))
    }

    func borderedPaper(_ radius: CGFloat = 8, width: CGFloat = 0.8) -> some View {
        background(Theme.surface, in: RoundedRectangle(cornerRadius: radius)).paperOutline(radius, width: width)
    }

    func paperSheet(_ detents: Set<PresentationDetent>) -> some View {
        presentationDetents(detents).presentationDragIndicator(.visible)
            .presentationBackground(Theme.surface).presentationCornerRadius(16)
    }
}

func paperDivider() -> some View {
    Divider().overlay(Theme.divider.opacity(0.35)).padding(.horizontal, 16)
}
