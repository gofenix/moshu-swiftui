import SwiftUI
import MoshuCore

struct StatisticsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var minutes: Bool
    @Binding var selectedDay: Int
    private var streak: Int {
        var day = Calendar.current.startOfDay(for: Date()), count = 0
        if model.state.activity[Codec.dayKey(day), default: 0] == 0 { day = Calendar.current.date(byAdding: .day, value: -1, to: day)! }
        while model.state.activity[Codec.dayKey(day), default: 0] > 0 { count += 1; day = Calendar.current.date(byAdding: .day, value: -1, to: day)! }
        return count
    }
    var body: some View {
        let statistics = model.statistics
        let progress = statistics[model.state.selectedVocabId]
        TabPage(title: "图表") {
            today(statistics)
            mastery(progress).padding(.top, 24)
            trend.padding(.top, 24)
            rhythm.padding(.top, 24)
        }
    }
    private func today(_ statistics: StudyStatistics) -> some View {
        let due = statistics.due
        let todayMinutes = model.state.studyMinutes[Codec.dayKey(Date()), default: 0]
        return Button { model.destination = .learn } label: {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 12) {
                    todayMetric(due, label: "待复习")
                    metricDivider
                    todayMetric(statistics.newToday, label: "今日新学")
                    metricDivider
                    todayMetric(todayMinutes, label: "学习分钟")
                }
                HStack(spacing: 8) {
                    paperText(statistics.reviewed == 0 ? "从第一个词开始" : due > 0 ? "还有 \(due) 个词该复习了" : "记忆状态很好", 14).foregroundStyle(Theme.muted)
                    Spacer(minLength: 0)
                    symbol("arrow.right", size: 18).foregroundStyle(Theme.primary)
                }
                Rectangle().fill(Theme.divider).frame(height: 0.5)
            }.padding(.vertical, 8)
        }.buttonStyle(ReplicaPressStyle())
    }
    private var metricDivider: some View {
        Rectangle().fill(Theme.divider.opacity(0.6)).frame(width: 0.5, height: 28).accessibilityHidden(true)
    }
    private func todayMetric(_ value: Int, label: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: "\(value)").font(Theme.serif(34, bold: false)).monospacedDigit().foregroundStyle(Theme.primary).contentTransition(.numericText())
            Text(verbatim: label).font(.system(size: 12)).foregroundStyle(Theme.muted)
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
    private func mastery(_ progress: StudyStatistics.BookProgress) -> some View {
        let total = progress.total(model.book?.wordCount ?? 0)
        let mastered = progress.mastered
        let distribution: [(String, Int, Color)] = [
            ("稳固", mastered, Theme.primary),
            ("学习中", max(0, progress.learned - mastered), Theme.sage),
            ("待巩固", max(0, progress.reviewed - progress.learned), Theme.sand),
            ("未学习", max(0, total - progress.reviewed), Theme.mutedSurface)
        ]
        let segments = distribution.indices.filter { distribution[$0].1 > 0 }
        let segmentGap: CGFloat = 1.5
        let percentage = Double(mastered) / Double(max(1, total)) * 100
        return PaperCard(padding: 16, spacing: 0, alignment: .leading) {
            Button { model.destination = .books } label: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        paperText("当前词书掌握", 17, weight: .bold).foregroundStyle(Theme.ink).frame(minHeight: 24, alignment: .leading)
                        paperText(model.book?.name ?? "暂无词书", 12, weight: .medium).tracking(0.25).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true).frame(minHeight: 17, alignment: .leading)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                        symbol("chevron.right").foregroundStyle(Theme.subtle)
                    }
                    Text(verbatim: String(format: "%.1f%%", percentage)).font(Theme.serif(34, bold: false)).foregroundStyle(Theme.primary).minimumScaleFactor(0.5).lineLimit(1)
                        .contentTransition(.numericText(value: percentage)).accessibilityIdentifier("mastery-percentage")
                }
            }.buttonStyle(.plain)
            GeometryReader { proxy in
                let available = max(0, proxy.size.width - CGFloat(max(0, segments.count - 1)) * segmentGap)
                HStack(spacing: segmentGap) {
                    ForEach(segments, id: \.self) { i in
                        distribution[i].2.frame(width: available * Double(distribution[i].1) / Double(max(1, total)))
                    }
                }.frame(height: 12).clipShape(Capsule())
            }.frame(height: 12).padding(.top, 16)
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 12) {
                ForEach(distribution.indices, id: \.self) { i in
                    HStack(alignment: .top, spacing: 6) {
                        Circle().fill(distribution[i].2).frame(width: 8, height: 8).padding(.top, 4)
                        VStack(alignment: .leading, spacing: 3) {
                            paperText(distribution[i].0, 11, weight: .medium).foregroundStyle(Theme.muted)
                            Text(verbatim: "\(distribution[i].1)").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.ink)
                        }.fixedSize(horizontal: false, vertical: true)
                    }.accessibilityElement(children: .combine)
                }
            }.padding(.top, 12)
        }
    }
    private var trend: some View {
        let calendar = Calendar.current
        let now = Date()
        let days = (-13...0).map { calendar.date(byAdding: .day, value: $0, to: now)! }
        let daily = minutes ? model.state.studyMinutes : model.state.activity
        let values = days.map { daily[Codec.dayKey($0), default: 0] }
        let maximum = max(1, values.max() ?? 1)
        return PaperCard(padding: 16, spacing: 0) {
            HStack {
                paperText("近 14 天", 17, weight: .bold); Spacer()
                HStack(spacing: 0) {
                    ForEach([false, true], id: \.self) { value in
                        Button {
                            guard minutes != value else { return }
                            Haptics.select(); minutes = value
                        } label: { paperText(value ? "时长" : "答题数", 11, weight: .semibold).foregroundStyle(minutes == value ? Theme.paper : Theme.muted).frame(maxWidth: .infinity).padding(.vertical, 6).background(minutes == value ? Theme.primary : .clear, in: Capsule()) }.buttonStyle(.plain)
                    }
                }.padding(4).frame(width: 132, height: 40).background(Theme.mutedSurface, in: Capsule())
            }
            HStack {
                Button { selectDay(selectedDay - 1) } label: { symbol("chevron.left").frame(width: 48, height: 48) }.disabled(selectedDay == 0).accessibilityLabel("前一天")
                let c = Calendar.current.dateComponents([.month, .day], from: days[selectedDay])
                paperText("\(c.month!)月\(c.day!)日 · \(values[selectedDay]) \(minutes ? "分钟" : "次")", 12, weight: .medium).foregroundStyle(Theme.muted).frame(maxWidth: .infinity).accessibilityIdentifier("statistics-selected-day")
                Button { selectDay(selectedDay + 1) } label: { symbol("chevron.right").frame(width: 48, height: 48) }.disabled(selectedDay == 13).accessibilityLabel("后一天")
            }.foregroundStyle(Theme.muted).padding(.top, 4)
            GeometryReader { proxy in
                let slot = proxy.size.width / CGFloat(values.count)
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(values.indices, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(i == selectedDay ? Theme.primary : Theme.divider)
                            .frame(height: values[i] == 0 ? 5 : 14 + CGFloat(values[i]) / CGFloat(maximum) * 90)
                            .padding(.horizontal, 2).frame(width: slot)
                            .overlay(alignment: .top) {
                                if i == selectedDay && values[i] > 0 {
                                    Text(verbatim: "\(values[i])").font(.system(size: 10, weight: .bold))
                                        .monospacedDigit().foregroundStyle(Theme.primary)
                                        .padding(.horizontal, 4).padding(.vertical, 2)
                                        .background(Theme.mutedSurface, in: Capsule())
                                        .fixedSize().offset(y: -20)
                                        .accessibilityHidden(true).allowsHitTesting(false)
                                }
                            }
                    }
                }.frame(height: 128, alignment: .bottom)
                    .animation(reduceMotion ? nil : Motion.swap, value: values)
                    .contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .local) { location in
                        selectDay(Int(location.x / max(1, slot)))
                    }
                    .simultaneousGesture(DragGesture(minimumDistance: 20).onChanged { value in
                        if abs(value.translation.width) >= abs(value.translation.height) {
                            selectDay(Int(value.location.x / max(1, slot)))
                        }
                    })
            }.frame(height: 128).padding(.top, 8)
            Rectangle().fill(Theme.divider.opacity(0.65)).frame(height: 0.5).accessibilityHidden(true)
            GeometryReader { proxy in
                let slot = proxy.size.width / CGFloat(days.count)
                ForEach([0, 3, 6, 9, 13], id: \.self) { i in
                    let date = calendar.dateComponents([.month, .day], from: days[i])
                    Text(verbatim: "\(date.month!)/\(date.day!)").font(.system(size: 10)).foregroundStyle(Theme.muted)
                        .fixedSize().frame(width: slot * 2, alignment: i == 0 ? .leading : i == 13 ? .trailing : .center)
                        .position(x: i == 0 ? slot : i == 13 ? proxy.size.width - slot : (CGFloat(i) + 0.5) * slot, y: 7)
                }
            }.frame(height: 14).padding(.top, 6).accessibilityHidden(true)
        }
    }
    private func selectDay(_ index: Int) {
        let day = min(13, max(0, index))
        guard day != selectedDay else { return }
        Haptics.select()
        selectedDay = day
    }
    private var rhythm: some View {
        let now = Date(), cal = Calendar.current
        let today = cal.startOfDay(for: now), weekday = (cal.component(.weekday, from: now) + 5) % 7
        let start = cal.date(byAdding: .day, value: -weekday - 84, to: today)!
        return PaperCard(padding: 16, spacing: 0, alignment: .leading) {
            WordWrap(spacing: 12) {
                paperText("90 天学习节奏", 17, weight: .bold)
                paperText("\(cal.component(.month, from: now))月\(cal.component(.day, from: now))日止 · " + (streak > 0 ? "连续 \(streak) 天" : "今天开始也不晚"), 12, weight: .medium).foregroundStyle(Theme.muted)
            }
            GeometryReader { proxy in
                let size = max(1, (proxy.size.width - 48) / 13)
                HStack(spacing: 4) {
                    ForEach(0..<13) { col in
                        VStack(spacing: 4) {
                            ForEach(0..<7) { row in
                                let date = cal.date(byAdding: .day, value: col * 7 + row, to: start)!
                                let active = model.state.activity[Codec.dayKey(date), default: 0] > 0
                                RoundedRectangle(cornerRadius: 3).fill(date > today ? .clear : active ? Theme.primary.opacity(0.82) : Theme.mutedSurface).frame(width: size, height: size)
                                    .overlay {
                                        if cal.isDate(date, inSameDayAs: today) {
                                            RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.primary, lineWidth: 1)
                                        }
                                    }
                                    .accessibilityLabel("\(cal.component(.month, from: date))月\(cal.component(.day, from: date))日，\(active ? "已学习" : "无学习记录")").accessibilityHidden(date > today)
                            }
                        }
                    }
                }
            }.frame(height: 7 * ((Screen.width - 48 - 32 - 48) / 13) + 24).padding(.top, 16)
            paperText("每列一周 · 周一在上，周日在下", 11, weight: .medium).foregroundStyle(Theme.muted).padding(.top, 8)
        }
    }
}
