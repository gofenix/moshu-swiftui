import SwiftUI
import MoshuCore

struct BooksView: View {
    @Environment(AppModel.self) private var model
    @Binding var search: String
    @Binding var category: String
    private let categories = ["编程", "考试英语", "青少年英语", "综合"]
    var body: some View {
        let groups = Dictionary(grouping: model.books.filter { book in
            (category == "全部" || book.category == category) &&
                (search.isEmpty || (book.name + book.category + book.description).localizedCaseInsensitiveContains(search))
        }, by: \.category)
        let statistics = model.statistics
        TabPage(title: "词书") {
            SectionLabel("当前词书")
            if let book = model.book { current(book, progress: statistics[book.id]).padding(.top, 16) }
            HStack(spacing: 12) {
                symbol("magnifyingglass", size: 20).foregroundStyle(Theme.muted)
                TextField("搜索词书或分类", text: $search).font(Theme.paperFont(16)).tracking(0.5).autocorrectionDisabled().accessibilityIdentifier("book-search")
                if !search.isEmpty { Button { search = "" } label: { symbol("xmark", size: 20) }.accessibilityLabel("清空搜索") }
            }.padding(.horizontal, 16).frame(height: 56).borderedPaper().padding(.top, 24)
            ViewThatFits(in: .horizontal) {
                categoryChips(horizontalPadding: 10)
                ScrollView(.horizontal, showsIndicators: true) { categoryChips(horizontalPadding: 16).padding(.trailing, 8) }
            }.padding(.top, 12)
            if groups.isEmpty { EmptyHint(icon: "magnifyingglass", message: "没有找到相关词书").padding(.top, 20) }
            ForEach(categories.filter { groups[$0] != nil }, id: \.self) { group in
                let books = groups[group, default: []]
                SectionLabel("\(group) · \(books.count)").padding(.top, 20)
                PaperCard(padding: 0, spacing: 0) {
                    ForEach(books) { book in
                        bookRow(book, progress: statistics[book.id])
                        if book.id != books.last?.id { paperDivider() }
                    }
                }.padding(.top, 8)
            }
        }
    }
    private func categoryChips(horizontalPadding: CGFloat) -> some View {
        HStack(spacing: 6) {
            ForEach(["全部"] + categories, id: \.self) { value in
                Button { category = value } label: {
                    paperText(value, 12, weight: .semibold).foregroundStyle(category == value ? Theme.primary : Theme.muted)
                        .fixedSize().padding(.horizontal, horizontalPadding).frame(minHeight: 44)
                        .background(category == value ? Theme.primarySoft : .clear, in: RoundedRectangle(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(category == value ? .clear : Theme.divider, lineWidth: 0.8))
                }.buttonStyle(ReplicaPressStyle()).accessibilityIdentifier("category-" + value)
                    .accessibilityAddTraits(category == value ? .isSelected : [])
            }
        }.frame(height: 44)
    }
    private func current(_ book: Book, progress: StudyStatistics.BookProgress) -> some View {
        let total = progress.total(book.wordCount)
        return Button { model.select(book) } label: {
            PaperCard(padding: 16, spacing: 12) {
                HStack(spacing: 12) {
                    cover(book, width: 48, height: 58)
                    VStack(alignment: .leading, spacing: 4) {
                        paperText(book.name, 20).foregroundStyle(Theme.ink).lineLimit(1)
                        if !book.description.isEmpty && book.description != book.name { paperText(book.description, 12).foregroundStyle(Theme.muted).frame(minHeight: 17, alignment: .leading).lineLimit(1) }
                        paperText("当前词书 · 已学 \(progress.learned) / \(total)", 12).foregroundStyle(Theme.muted).frame(minHeight: 17, alignment: .leading)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    symbol("arrow.right").foregroundStyle(Theme.primary)
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) { Theme.mutedSurface; Theme.sage.frame(width: proxy.size.width * Double(progress.learned) / Double(max(1, total))) }.clipShape(Capsule())
                }.frame(height: 6)
            }
        }.buttonStyle(ReplicaPressStyle()).accessibilityLabel("当前词书：\(book.name)")
    }
    private func bookRow(_ book: Book, progress: StudyStatistics.BookProgress) -> some View {
        let total = progress.total(book.wordCount)
        let selected = model.state.selectedVocabId == book.id
        return Button { model.select(book) } label: {
            HStack(spacing: 12) {
                cover(book, width: 38, height: 46)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) { paperText(book.name, 16).frame(minHeight: 24).foregroundStyle(selected ? Theme.primary : Theme.ink).lineLimit(1); if selected { SoftTag(text: "当前") } }
                    paperText(progress.due > 0 ? "待复习 \(progress.due) · 已学 \(progress.learned) / \(total)" : "已学 \(progress.learned) / \(total)", 11, weight: .medium).foregroundStyle(Theme.muted).lineLimit(1).frame(minHeight: 16, alignment: .leading)
                }.frame(maxWidth: .infinity, alignment: .leading)
                symbol("chevron.right").foregroundStyle(Theme.subtle)
            }.padding(.horizontal, 16).padding(.vertical, 12).contentShape(Rectangle())
        }.buttonStyle(ReplicaPressStyle()).accessibilityLabel(book.name).accessibilityIdentifier("book-" + book.id)
    }
    private func cover(_ book: Book, width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            Theme.primarySoft
            paperText(String(book.name.prefix(1)), width * 0.48, weight: .medium).foregroundStyle(Theme.primary)
        }.frame(width: width, height: height).clipShape(RoundedRectangle(cornerRadius: 4))
            .accessibilityHidden(true)
    }
}
