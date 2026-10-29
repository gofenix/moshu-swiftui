import SwiftUI
import MoshuCore

struct BooksView: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var category = "全部"
    private let categories = ["编程", "考试英语", "青少年英语", "综合"]
    private var filtered: [Book] { model.books.filter { (category == "全部" || $0.category == category) && (search.isEmpty || ($0.name + $0.category + $0.description).localizedCaseInsensitiveContains(search)) } }
    private func progress(_ book: Book) -> (learned: Int, total: Int, due: Int) {
        let reviews = model.state.reviews.values.filter { Learning.vocabID(from: $0.wordId) == book.id && !model.state.removed.contains($0.wordId) && $0.lastReviewedAt != nil }
        let removed = model.state.removed.filter { Learning.vocabID(from: $0) == book.id }.count
        return (reviews.filter { $0.repetitions > 0 }.count, max(0, book.wordCount - removed), reviews.filter { ($0.dueAt ?? .distantFuture) <= Date() }.count)
    }
    var body: some View {
        TabPage(title: "词书") {
            SectionLabel("当前词书")
            if let book = model.book { current(book).padding(.top, 16) }
            HStack(spacing: 12) {
                MIcon(name: "search_rounded", size: 20).foregroundStyle(Theme.muted)
                TextField("搜索词书或分类", text: $search).font(Theme.paperFont(16)).tracking(0.5).autocorrectionDisabled().accessibilityIdentifier("book-search")
                if !search.isEmpty { Button { search = "" } label: { MIcon(name: "close_rounded", size: 20) }.accessibilityLabel("清空搜索") }
            }.padding(.horizontal, 16).frame(height: 56).background(Theme.surface, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.divider, lineWidth: 0.8)).padding(.top, 24)
            ViewThatFits(in: .horizontal) {
                categoryChips(horizontalPadding: 10)
                ScrollView(.horizontal, showsIndicators: true) { categoryChips(horizontalPadding: 16).padding(.trailing, 8) }
            }.padding(.top, 12)
            if filtered.isEmpty { EmptyHint(icon: "search_off_outlined", message: "没有找到相关词书").padding(.top, 20) }
            ForEach(categories.filter { group in filtered.contains { $0.category == group } }, id: \.self) { group in
                let books = filtered.filter { $0.category == group }
                SectionLabel("\(group) · \(books.count)").padding(.top, 20)
                PaperCard(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(books) { book in
                            bookRow(book)
                            if book.id != books.last?.id { Divider().overlay(Theme.divider.opacity(0.35)).padding(.horizontal, 16) }
                        }
                    }
                }.padding(.top, 8)
            }
        }
    }
    private func categoryChips(horizontalPadding: CGFloat) -> some View {
        HStack(spacing: 6) {
            ForEach(["全部"] + categories, id: \.self) { value in
                Button { category = value } label: {
                    Text(verbatim: value).font(Theme.paperFont(12, weight: .semibold)).foregroundStyle(category == value ? Theme.primary : Theme.muted)
                        .fixedSize().padding(.horizontal, horizontalPadding).frame(height: 36)
                        .background(category == value ? Theme.primarySoft : .clear, in: Capsule())
                        .overlay(Capsule().stroke(category == value ? .clear : Theme.divider, lineWidth: 0.8))
                }.buttonStyle(.plain).accessibilityIdentifier("category-" + value)
                    .accessibilityAddTraits(category == value ? .isSelected : [])
            }
        }.frame(height: 44)
    }
    private func current(_ book: Book) -> some View {
        let p = progress(book)
        return Button { model.select(book) } label: {
            PaperCard(padding: 16) {
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        cover(book, tint: Theme.primary, width: 48, height: 58)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: book.name).font(Theme.paperFont(20)).foregroundStyle(Theme.ink).lineLimit(1)
                            if !book.description.isEmpty && book.description != book.name { Text(verbatim: book.description).font(Theme.paperFont(12)).foregroundStyle(Theme.muted).frame(minHeight: 17, alignment: .leading).lineLimit(1) }
                            Text(verbatim: "当前词书 · 已学 \(p.learned) / \(p.total)").font(Theme.paperFont(12)).foregroundStyle(Theme.muted).frame(minHeight: 17, alignment: .leading)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        MIcon(name: "arrow_forward_rounded").foregroundStyle(Theme.primary)
                    }
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) { Theme.mutedSurface; Theme.sage.frame(width: proxy.size.width * Double(p.learned) / Double(max(1, p.total))) }.clipShape(Capsule())
                    }.frame(height: 6)
                }
            }
        }.buttonStyle(ReplicaPressStyle()).accessibilityLabel("当前词书：\(book.name)")
    }
    private func bookRow(_ book: Book) -> some View {
        let p = progress(book), selected = model.state.selectedVocabId == book.id
        let tint: Color = book.category == "编程" ? Theme.primary : book.category == "考试英语" ? Theme.color(0xB4693A) : book.category == "青少年英语" ? Theme.sage : Theme.color(0xB08A3E)
        return Button { model.select(book) } label: {
            HStack(spacing: 12) {
                cover(book, tint: tint, width: 38, height: 46)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) { Text(verbatim: book.name).font(Theme.paperFont(16)).frame(minHeight: 24).foregroundStyle(selected ? Theme.primary : Theme.ink).lineLimit(1); if selected { SoftTag(text: "当前") } }
                    Text(verbatim: p.due > 0 ? "待复习 \(p.due) · 已学 \(p.learned) / \(p.total)" : "已学 \(p.learned) / \(p.total)").font(Theme.paperFont(11, weight: .medium)).foregroundStyle(Theme.muted).lineLimit(1).frame(minHeight: 16, alignment: .leading)
                }.frame(maxWidth: .infinity, alignment: .leading)
                MIcon(name: "chevron_right_rounded").foregroundStyle(Theme.subtle)
            }.padding(.horizontal, 16).padding(.vertical, 12).contentShape(Rectangle())
        }.buttonStyle(ReplicaPressStyle()).accessibilityLabel(book.name).accessibilityIdentifier("book-" + book.id)
    }
    private func cover(_ book: Book, tint: Color, width: CGFloat, height: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            Theme.surface
            tint.opacity(0.14)
            if contrast != .increased {
                Image("InkMountains").resizable().scaledToFill().frame(width: width, height: height / 2).clipped().opacity(0.3)
            }
            Text(verbatim: String(book.name.prefix(1))).font(Theme.paperFont(width * 0.48)).foregroundStyle(Theme.ink)
                .frame(width: width, height: height)
        }.frame(width: width, height: height).clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(tint.opacity(0.12), lineWidth: 0.5))
            .accessibilityHidden(true)
    }
}
