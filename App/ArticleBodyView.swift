import SwiftUI

/// The original Text.rich uses WidgetSpan for underlined target-word buttons.
/// Keep those spans as SwiftUI buttons, including their accessibility actions.
struct ArticleBodyView: View {
    let text: String
    let pool: [[String: String]]
    var onWord: ([String: String]) -> Void
    private struct Token: Identifiable {
        let id: Int
        let text: String
        var entry: [String: String]? = nil
        var space = false
        var newline = false
    }
    private var tokens: [Token] {
        let entries = Dictionary(pool.compactMap { entry -> (String, [String: String])? in
            guard let word = entry["word"], !word.isEmpty else { return nil }; return (word.lowercased(), entry)
        }, uniquingKeysWith: { _, last in last })
        let targets = entries.keys.sorted { $0.count > $1.count }.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        let matcher = targets.isEmpty ? nil : try? NSRegularExpression(pattern: "(?i)\\b(?:" + targets + ")\\b")
        let whitespace = try! NSRegularExpression(pattern: "\\n|[^\\S\\n]+|[^\\s]+")
        var result: [Token] = [], space = false
        func plain(_ value: String) {
            for match in whitespace.matches(in: value, range: NSRange(value.startIndex..., in: value)) {
                let part = String(value[Range(match.range, in: value)!])
                if part == "\n" { result.append(Token(id: result.count, text: "", newline: true)); space = false }
                else if part.allSatisfy(\.isWhitespace) { space = true }
                else { result.append(Token(id: result.count, text: part, space: space)); space = false }
            }
        }
        var cursor = text.startIndex
        for match in matcher?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? [] {
            guard let range = Range(match.range, in: text) else { continue }
            plain(String(text[cursor..<range.lowerBound]))
            let value = String(text[range]); result.append(Token(id: result.count, text: value, entry: entries[value.lowercased()], space: space)); space = false; cursor = range.upperBound
        }
        plain(String(text[cursor...])); return result
    }
    var body: some View {
        ArticleFlow {
            ForEach(tokens) { token in
                Group {
                    if token.newline { Color.clear.frame(width: 0, height: 0) }
                    else if let entry = token.entry {
                        Button { onWord(entry) } label: {
                            Text(verbatim: token.text).font(.system(size: 18, weight: .bold)).foregroundStyle(Theme.ink).padding(.horizontal, 3).padding(.bottom, 5)
                                .overlay(alignment: .bottom) { Rectangle().fill(Theme.target).frame(height: 5) }
                        }.buttonStyle(ReplicaPressStyle()).accessibilityLabel(token.text).accessibilityHint("查看释义").accessibilityIdentifier("article-word-" + (entry["word"] ?? token.text))
                    } else { Text(verbatim: token.text).font(.system(size: 18)).foregroundStyle(Theme.ink) }
                }.layoutValue(key: ArticleNewline.self, value: token.newline).layoutValue(key: ArticleSpace.self, value: token.space)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
private struct ArticleNewline: LayoutValueKey { static let defaultValue = false }
private struct ArticleSpace: LayoutValueKey { static let defaultValue = false }
private struct ArticleFlow: Layout {
    private let lineHeight: CGFloat = 18 * 1.85
    private let space = (" " as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 18)]).width
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (height: CGFloat, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, points: [CGPoint] = []
        let font = UIFont.systemFont(ofSize: 18)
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
