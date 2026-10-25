import SwiftUI
import MoshuCore

struct BooksView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var category = "全部"
    private var filtered: [Book] {
        model.books.filter { (category == "全部" || $0.category == category) && (search.isEmpty || ($0.name + $0.description + $0.category).localizedCaseInsensitiveContains(search)) }
    }
    var body: some View {
        List {
            if let book = model.book {
                Section("正在学习") {
                    NavigationLink { BookBrowser(book: book) } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("\(book.emoji) \(book.name)").font(.headline)
                            Text("\(model.learned.count) / \(model.available.count) 词已学").font(.caption).foregroundStyle(.secondary)
                            ProgressView(value: Double(model.learned.count), total: Double(max(1, model.available.count)))
                        }.padding(.vertical, 8)
                    }
                }
            }
            Section {
                Picker("分类", selection: $category) {
                    ForEach(["全部", "编程", "考试英语", "青少年英语", "综合"], id: \.self) { Text($0) }
                }
            }
            Section("词书 · \(filtered.count) 本") {
                ForEach(filtered) { book in
                    Button { model.select(book) } label: {
                        HStack(spacing: 16) {
                            Text(book.emoji).font(.largeTitle)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(book.name).font(.headline).foregroundStyle(.primary)
                                Text("\(book.category) · \(book.wordCount) 词").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if model.state.selectedVocabId == book.id { Image(systemName: "checkmark.circle.fill") }
                        }.padding(.vertical, 10)
                    }.accessibilityIdentifier("book-\(book.id)")
                        .contextMenu { NavigationLink("浏览单词") { BookBrowser(book: book) } }
                }
            }
            Section { Text("词库来源：Qwerty Learner\n43 本 · 160693 词 · 离线可用").font(.caption).foregroundStyle(.secondary) }
        }
        .paperScreen().navigationTitle("词书")
        .searchable(text: $search, prompt: "搜索词书")
    }
}

struct BookBrowser: View {
    @Environment(AppModel.self) private var model
    let book: Book
    @State private var words: [Word] = []
    @State private var search = ""
    @State private var filter = "全部"
    @State private var detail: Word?
    @State private var loadError: String?
    private var filtered: [Word] {
        words.filter { word in
            !model.state.removed.contains(word.id) &&
            (filter != "收藏" || model.state.favorites.contains(word.id)) &&
            (filter != "已学" || model.state.reviews[word.id]?.lastReviewedAt != nil) &&
            (search.isEmpty || word.word.localizedCaseInsensitiveContains(search) || word.translation.localizedCaseInsensitiveContains(search))
        }
    }
    var body: some View {
        List {
            Picker("筛选", selection: $filter) { ForEach(["全部", "已学", "收藏"], id: \.self) { Text($0) } }.pickerStyle(.segmented)
            if let loadError { Text(loadError).foregroundStyle(.secondary) }
            ForEach(filtered) { word in
                Button { detail = word } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(word.word).font(.headline).foregroundStyle(.primary)
                            if model.state.favorites.contains(word.id) { Image(systemName: "star.fill") }
                            Spacer()
                            Text(model.state.reviews[word.id]?.mastery ?? "待学习").font(.caption).foregroundStyle(.secondary)
                        }
                        Text(word.translation).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                    }.padding(.vertical, 5)
                }
            }
        }
        .paperScreen().navigationTitle(book.name).navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "单词或释义")
        .task { do { let id = book.id; words = try await Task.detached { try Catalog.words(id) }.value } catch { loadError = error.localizedDescription } }
        .sheet(item: $detail) { WordDetail(word: $0) }
    }
}
