import SwiftUI
import Charts
import MoshuCore

struct StatisticsView: View {
    @Environment(AppModel.self) private var model
    @State private var metric = "答题次数"
    @State private var selectedDay: Date?
    @State private var detail: Word?
    private let levels = ["熟悉", "认识", "模糊", "陌生", "待学习"]
    private var days: [Date] { (-13...0).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: Date()) } }
    private var heatDays: [Date] { (-89...0).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: Date()) } }
    private var newToday: Int { model.state.reviews.values.filter { $0.firstReviewedAt.map { Calendar.current.isDateInToday($0) } == true && !model.state.removed.contains($0.wordId) }.count }
    private var learnedByBook: [String: Int] {
        Dictionary(grouping: model.state.reviews.values.filter { $0.lastReviewedAt != nil && !model.state.removed.contains($0.wordId) }, by: { Learning.vocabID(from: $0.wordId) }).mapValues(\.count)
    }
    private var streak: Int {
        var day = Calendar.current.startOfDay(for: Date()), count = 0
        if model.state.activity[Codec.dayKey(day), default: 0] == 0 { day = Calendar.current.date(byAdding: .day, value: -1, to: day)! }
        while model.state.activity[Codec.dayKey(day), default: 0] > 0 { count += 1; day = Calendar.current.date(byAdding: .day, value: -1, to: day)! }
        return count
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 12) {
                    metricCard("连续学习", "\(streak) 天", "flame")
                    metricCard("累计学习", "\(model.state.studyMinutes.values.reduce(0, +)) 分", "timer")
                }
                VStack(alignment: .leading, spacing: 16) {
                    HStack { Text("今天").font(.headline); Spacer(); Button("去学习") { model.destination = .learn } }
                    HStack {
                        number("到期", model.due.count)
                        number("首次学习", newToday)
                        number("学习分钟", model.state.studyMinutes[Codec.dayKey(Date()), default: 0])
                    }
                }.paperCard()
                VStack(alignment: .leading, spacing: 18) {
                    Text("近 14 天").font(.headline)
                    Picker("趋势", selection: $metric) { Text("答题次数").tag("答题次数"); Text("学习分钟").tag("学习分钟") }.pickerStyle(.segmented)
                    Chart(days, id: \.self) { day in
                        BarMark(x: .value("日期", day, unit: .day), y: .value(metric, (metric == "答题次数" ? model.state.activity : model.state.studyMinutes)[Codec.dayKey(day), default: 0]))
                            .foregroundStyle(Theme.accent.gradient).cornerRadius(3)
                    }.chartXSelection(value: $selectedDay)
                        .chartXAxis { AxisMarks(values: .stride(by: .day, count: 4)) { _ in AxisValueLabel(format: .dateTime.month().day()) } }
                        .frame(height: 180)
                    if let selectedDay { Text("\(Codec.dayKey(selectedDay))：\((metric == "答题次数" ? model.state.activity : model.state.studyMinutes)[Codec.dayKey(selectedDay), default: 0])").font(.caption).foregroundStyle(.secondary) }
                }.paperCard()
                VStack(alignment: .leading, spacing: 16) {
                    Text("近 90 天学习足迹").font(.headline)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 15), spacing: 4) {
                        ForEach(heatDays, id: \.self) { day in
                            RoundedRectangle(cornerRadius: 3).fill(model.state.activity[Codec.dayKey(day), default: 0] > 0 ? Theme.sage : Color.secondary.opacity(0.1)).frame(height: 16)
                                .accessibilityLabel("\(Codec.dayKey(day))：\(model.state.activity[Codec.dayKey(day), default: 0]) 次")
                        }
                    }
                }.paperCard()
                VStack(alignment: .leading, spacing: 16) {
                    Text(model.book?.name ?? "暂无词书").font(.headline)
                    Chart(levels, id: \.self) { level in
                        SectorMark(angle: .value("词数", count(level)), innerRadius: .ratio(0.65), angularInset: 2).foregroundStyle(by: .value("掌握程度", level))
                    }.chartForegroundStyleScale(domain: levels, range: [Theme.sage, Color.green, .orange, .red, .gray.opacity(0.3)]).frame(height: 200)
                    HStack {
                        number("稳固", count("熟悉") + count("认识"))
                        number("学习中", count("模糊") + count("陌生"))
                        number("待巩固", count("陌生"))
                    }
                    ForEach(levels, id: \.self) { level in
                        NavigationLink { MasteryWords(level: level) } label: {
                            HStack { Text(level).foregroundStyle(.primary); Spacer(); Text("\(count(level))"); Image(systemName: "chevron.right").font(.caption) }.padding(.vertical, 6)
                        }
                    }
                }.paperCard()
                VStack(alignment: .leading, spacing: 16) {
                    Text("各词书进度").font(.headline)
                    ForEach(model.books.filter { learnedByBook[$0.id, default: 0] > 0 }) { book in
                        Button { model.select(book) } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack { Text(book.name).foregroundStyle(.primary); Spacer(); Text("\(learnedByBook[book.id, default: 0]) / \(book.wordCount)").font(.caption).foregroundStyle(.secondary) }
                                ProgressView(value: Double(learnedByBook[book.id, default: 0]), total: Double(max(1, book.wordCount)))
                            }
                        }
                    }
                    if learnedByBook.isEmpty { Text("尚无学习记录").font(.caption).foregroundStyle(.secondary) }
                }.paperCard()
            }.padding(20)
        }.background(Theme.paper).navigationTitle("图表")
    }
    private func count(_ level: String) -> Int { model.available.filter { (model.state.reviews[$0.id]?.mastery ?? "待学习") == level }.count }
    private func metricCard(_ label: String, _ value: String, _ icon: String) -> some View {
        VStack(alignment: .leading, spacing: 12) { Label(label, systemImage: icon).font(.caption).foregroundStyle(.secondary); Text(value).font(.title2.bold()).monospacedDigit() }.paperCard()
    }
    private func number(_ label: String, _ count: Int) -> some View {
        VStack(spacing: 8) { Text("\(count)").font(.title2.bold()).monospacedDigit(); Text(label).font(.caption).foregroundStyle(.secondary) }.frame(maxWidth: .infinity)
    }
}

struct MasteryWords: View {
    @Environment(AppModel.self) private var model
    let level: String
    @State private var detail: Word?
    var body: some View {
        List(model.available.filter { (model.state.reviews[$0.id]?.mastery ?? "待学习") == level }) { word in
            Button { detail = word } label: {
                VStack(alignment: .leading, spacing: 6) { Text(word.word).font(.headline).foregroundStyle(.primary); Text(word.translation).font(.caption).foregroundStyle(.secondary) }
            }
        }.paperScreen().navigationTitle(level).sheet(item: $detail) { WordDetail(word: $0) }
    }
}
