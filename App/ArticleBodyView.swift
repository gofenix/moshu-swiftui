import SwiftUI
import MoshuCore

/// The original Text.rich uses WidgetSpan for underlined target-word buttons.
/// Keep those spans as SwiftUI buttons, including their accessibility actions.
struct ArticleBodyView: View {
    @ScaledMetric(relativeTo: .body) private var fontSize: CGFloat = 18
    let tokens: [ArticleText.Token]
    var onWord: ([String: String]) -> Void

    var body: some View {
        ArticleFlow(fontSize: fontSize) {
            ForEach(tokens) { token in
                Group {
                    if token.newline { Color.clear.frame(width: 0, height: 0) }
                    else if let entry = token.entry {
                        Button { onWord(entry) } label: {
                            Text(verbatim: token.text).font(Theme.serif(18, bold: false)).foregroundStyle(Theme.primary).padding(.vertical, 5)
                                .overlay(alignment: .bottom) { Rectangle().fill(Theme.primary).frame(height: 0.8) }
                        }.buttonStyle(ReplicaPressStyle()).accessibilityLabel(token.text).accessibilityHint("查看释义").accessibilityIdentifier("article-word-" + (entry["word"] ?? token.text))
                    } else { Text(verbatim: token.text).font(Theme.serif(18, bold: false)).foregroundStyle(Theme.ink) }
                }.layoutValue(key: ArticleNewline.self, value: token.newline).layoutValue(key: ArticleSpace.self, value: token.space)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
private struct ArticleNewline: LayoutValueKey { static let defaultValue = false }
private struct ArticleSpace: LayoutValueKey { static let defaultValue = false }
private struct ArticleFlow: Layout {
    var fontSize: CGFloat
    private var lineHeight: CGFloat { fontSize * 1.85 }
    private var font: UIFont { UIFont(name: "Charter", size: fontSize) ?? UIFont.systemFont(ofSize: fontSize) }
    private var space: CGFloat { (" " as NSString).size(withAttributes: [.font: font]).width }
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (height: CGFloat, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, points: [CGPoint] = []
        for view in subviews {
            if view[ArticleNewline.self] { points.append(CGPoint(x: x, y: y)); x = 0; y += lineHeight; continue }
            let size = view.sizeThatFits(.unspecified)
            let gap = x > 0 && view[ArticleSpace.self] ? space : 0
            if x > 0 && x + gap + size.width > width { x = 0; y += lineHeight } else { x += gap }
            let baseline = view.dimensions(in: .unspecified)[.firstTextBaseline]
            points.append(CGPoint(x: x, y: y + (lineHeight - font.lineHeight) / 2 + font.ascender - baseline))
            x += size.width
        }
        return (subviews.isEmpty ? 0 : y + lineHeight, points)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { let width = proposal.width ?? 360; return CGSize(width: width, height: arrange(width, subviews).height) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let layout = arrange(bounds.width, subviews)
        for (view, point) in zip(subviews, layout.points) { view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), anchor: .topLeading, proposal: .unspecified) }
    }
}
