import SwiftUI
import MoshuCore

struct StatisticsView: View {
    @Environment(AppModel.self) private var model
    @State private var minutes = false
    @State private var selectedDay = 13
    private var days: [Date] { (-13...0).map { Calendar.current.date(byAdding: .day, value: $0, to: Date())! } }
    private var reviews: [Review] { model.state.reviews.values.filter { $0.lastReviewedAt != nil && !model.state.removed.contains($0.wordId) } }
    private var current: [Review] { reviews.filter { Learning.vocabID(from: $0.wordId) == model.state.selectedVocabId } }
    private var total: Int { max(0, (model.book?.wordCount ?? 0) - model.state.removed.filter { Learning.vocabID(from: $0) == model.state.selectedVocabId }.count) }
    private var mastered: Int { current.filter { ["熟悉", "认识"].contains($0.mastery) }.count }
    private var learned: Int { current.filter { $0.repetitions > 0 }.count }
    private var due: Int { reviews.filter { ($0.dueAt ?? .distantFuture) <= Date() }.count }
    private var newToday: Int { reviews.filter { $0.firstReviewedAt.map { Calendar.current.isDateInToday($0) } == true }.count }
    private var todayMinutes: Int { model.state.studyMinutes[Codec.dayKey(Date()), default: 0] }
    private var distribution: [(String, Int, Color)] { [("稳固", mastered, Theme.familiar), ("学习中", max(0, learned - mastered), Theme.sage), ("待巩固", max(0, current.count - learned), Theme.color(0xB9C9DC, 0x576B85)), ("未学习", max(0, total - current.count), Theme.divider)] }
    private var values: [Int] { days.map { (minutes ? model.state.studyMinutes : model.state.activity)[Codec.dayKey($0), default: 0] } }
    private var streak: Int {
        var day = Calendar.current.startOfDay(for: Date()), count = 0
        if model.state.activity[Codec.dayKey(day), default: 0] == 0 { day = Calendar.current.date(byAdding: .day, value: -1, to: day)! }
        while model.state.activity[Codec.dayKey(day), default: 0] > 0 { count += 1; day = Calendar.current.date(byAdding: .day, value: -1, to: day)! }
        return count
    }
    var body: some View {
        TabPage(title: "图表") {
            today
            mastery.padding(.top, 24)
            trend.padding(.top, 24)
            rhythm.padding(.top, 24)
        }
    }
    private var today: some View {
        Button { model.destination = .learn } label: {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    todayMetric(due, label: "待复习")
                    todayMetric(newToday, label: "今日新学")
                    todayMetric(todayMinutes, label: "学习分钟")
                }
                HStack(spacing: 8) {
                    Text(verbatim: reviews.isEmpty ? "从第一个词开始" : due > 0 ? "还有 \(due) 个词该复习了" : "记忆状态很好")
                        .font(Theme.paperFont(14)).foregroundStyle(Theme.muted)
                    Spacer(minLength: 0)
                    MIcon(name: "arrow_forward_rounded", size: 18).foregroundStyle(Theme.primary)
                }
                Rectangle().fill(Theme.divider).frame(height: 0.5)
            }.padding(.vertical, 8)
        }.buttonStyle(ReplicaPressStyle())
    }
    private func todayMetric(_ value: Int, label: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: "\(value)").font(Theme.serif(34, bold: false)).monospacedDigit().foregroundStyle(Theme.primary)
            Text(verbatim: label).font(.system(size: 12)).foregroundStyle(Theme.muted)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
    private var mastery: some View {
        PaperCard(padding: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Button { model.destination = .books } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: "当前词书掌握").font(Theme.paperFont(17, weight: .bold)).foregroundStyle(Theme.ink).frame(minHeight: 24, alignment: .leading)
                            Text(verbatim: model.book?.name ?? "暂无词书").font(Theme.paperFont(12, weight: .medium)).tracking(0.25).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true).frame(minHeight: 17, alignment: .leading)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                            MIcon(name: "chevron_right_rounded").foregroundStyle(Theme.subtle)
                        }
                        Text(verbatim: String(format: "%.1f%%", Double(mastered) / Double(max(1, total)) * 100)).font(Theme.serif(34, bold: false)).foregroundStyle(Theme.familiar).minimumScaleFactor(0.5).lineLimit(1).accessibilityIdentifier("mastery-percentage")
                    }
                }.buttonStyle(.plain)
                GeometryReader { proxy in
                    HStack(spacing: 0) { ForEach(distribution.indices, id: \.self) { i in distribution[i].2.frame(width: proxy.size.width * Double(distribution[i].1) / Double(max(1, total))) } }.frame(height: 12).clipShape(Capsule())
                }.frame(height: 12).padding(.top, 16)
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 12) {
                    ForEach(distribution.indices, id: \.self) { i in
                        HStack(alignment: .top, spacing: 6) {
                            Circle().fill(distribution[i].2).frame(width: 8, height: 8).padding(.top, 4)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(verbatim: distribution[i].0).font(Theme.paperFont(11, weight: .medium)).foregroundStyle(Theme.muted)
                                Text(verbatim: "\(distribution[i].1)").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink)
                            }.fixedSize(horizontal: false, vertical: true)
                        }.accessibilityElement(children: .combine)
                    }
                }.padding(.top, 12)
            }
        }
    }
    private var trend: some View {
        PaperCard(padding: 16) {
            VStack(spacing: 0) {
                HStack {
                    Text(verbatim: "近 14 天").font(Theme.paperFont(17, weight: .bold)); Spacer()
                    HStack(spacing: 0) {
                        ForEach([false, true], id: \.self) { value in
                            Button { minutes = value } label: { Text(verbatim: value ? "时长" : "答题数").font(Theme.paperFont(11, weight: .semibold)).foregroundStyle(minutes == value ? Theme.paper : Theme.muted).frame(maxWidth: .infinity).padding(.vertical, 6).background(minutes == value ? Theme.familiar : .clear, in: Capsule()) }.buttonStyle(.plain)
                        }
                    }.padding(4).frame(width: 132, height: 40).background(Theme.mutedSurface, in: Capsule())
                }
                HStack {
                    Button { selectedDay = max(0, selectedDay - 1) } label: { MIcon(name: "chevron_left_rounded").frame(width: 48, height: 48) }.disabled(selectedDay == 0).accessibilityLabel("前一天")
                    let c = Calendar.current.dateComponents([.month, .day], from: days[selectedDay])
                    Text(verbatim: "\(c.month!)月\(c.day!)日 · \(values[selectedDay]) \(minutes ? "分钟" : "次")").font(Theme.paperFont(12, weight: .medium)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity).accessibilityIdentifier("statistics-selected-day")
                    Button { selectedDay = min(13, selectedDay + 1) } label: { MIcon(name: "chevron_right_rounded").frame(width: 48, height: 48) }.disabled(selectedDay == 13).accessibilityLabel("后一天")
                }.foregroundStyle(Theme.muted).padding(.top, 4)
                GeometryReader { proxy in
                    HStack(alignment: .bottom, spacing: 0) {
                        ForEach(values.indices, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 3).fill(i == selectedDay ? Theme.familiar : Theme.sage.opacity(0.28))
                                .frame(height: values[i] == 0 ? 5 : 14 + CGFloat(values[i]) / CGFloat(max(1, values.max() ?? 1)) * 100).padding(.horizontal, 2)
                        }
                    }.frame(height: 128, alignment: .bottom).contentShape(Rectangle())
                        .onTapGesture(coordinateSpace: .local) { location in
                            selectedDay = min(13, max(0, Int(location.x / proxy.size.width * 14)))
                        }
                        .simultaneousGesture(DragGesture(minimumDistance: 20).onChanged { value in
                            if abs(value.translation.width) >= abs(value.translation.height) {
                                selectedDay = min(13, max(0, Int(value.location.x / proxy.size.width * 14)))
                            }
                        })
                }.frame(height: 128).padding(.top, 8)
                HStack(spacing: 0) {
                    ForEach(days.indices, id: \.self) { i in
                        let date = Calendar.current.dateComponents([.month, .day], from: days[i])
                        Text(verbatim: "\(date.month!)/\(date.day!)").font(.system(size: 8)).foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity).accessibilityHidden(true)
                    }
                }.padding(.top, 6)
            }
        }
    }
    private var rhythm: some View {
        let now = Date(), cal = Calendar.current
        let today = cal.startOfDay(for: now), weekday = (cal.component(.weekday, from: now) + 5) % 7
        let start = cal.date(byAdding: .day, value: -weekday - 84, to: today)!
        return PaperCard(padding: 16) {
            VStack(alignment: .leading, spacing: 0) {
                WordWrap(spacing: 12) {
                    Text(verbatim: "90 天学习节奏").font(Theme.paperFont(17, weight: .bold))
                    Text(verbatim: "\(cal.component(.month, from: now))月\(cal.component(.day, from: now))日止 · " + (streak > 0 ? "连续 \(streak) 天" : "今天开始也不晚")).font(Theme.paperFont(12, weight: .medium)).foregroundStyle(Theme.muted)
                }
                GeometryReader { proxy in
                    let size = max(1, (proxy.size.width - 48) / 13)
                    HStack(spacing: 4) {
                        ForEach(0..<13) { col in
                            VStack(spacing: 4) {
                                ForEach(0..<7) { row in
                                    let date = cal.date(byAdding: .day, value: col * 7 + row, to: start)!
                                    let active = model.state.activity[Codec.dayKey(date), default: 0] > 0
                                    RoundedRectangle(cornerRadius: 3).fill(date > today ? .clear : active ? Theme.sage.opacity(0.86) : Theme.mutedSurface).frame(width: size, height: size)
                                        .accessibilityLabel("\(cal.component(.month, from: date))月\(cal.component(.day, from: date))日，\(active ? "已学习" : "无学习记录")").accessibilityHidden(date > today)
                                }
                            }
                        }
                    }
                }.frame(height: 7 * ((Screen.width - 48 - 32 - 48) / 13) + 24).padding(.top, 16)
                Text(verbatim: "每列一周 · 周一在上，周日在下").font(Theme.paperFont(11, weight: .medium)).foregroundStyle(Theme.muted).padding(.top, 8)
            }
        }
    }
}
