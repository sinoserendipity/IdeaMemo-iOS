import SwiftUI
import Foundation

/// GitHub-style contribution heatmap for the last 12 months (mirrors Android `HeatContent`).
/// Shown at the top of the stats page.
struct HeatMapView: View {
    @Environment(NoteStore.self) private var store
    @Environment(AppSettings.self) private var settings

    @State private var selectedDay: Date?

    private let calendar = Calendar.current
    private let cellSize: CGFloat = 12
    private let cellSpacing: CGFloat = 3
    private let weekdayColumnWidth: CGFloat = 14

    private struct HeatWeek: Identifiable {
        let id: Int
        let days: [Date?]
        let monthLabel: String?
    }

    private static let monthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "M月"
        return formatter
    }()

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    // MARK: - Data

    private var today: Date {
        calendar.startOfDay(for: Date())
    }

    private var startDay: Date {
        let today = self.today
        guard let start = calendar.date(byAdding: .month, value: -12, to: today) else { return today }
        return calendar.startOfDay(for: start)
    }

    private var counts: [Date: Int] {
        store.dayCounts(useUpdateTime: settings.sortTime.usesUpdateTime)
    }

    private var rangeCounts: [Date: Int] {
        let all = counts
        let start = startDay
        let end = today
        return all.filter { $0.key >= start && $0.key <= end }
    }

    private var activeDays: Int {
        rangeCounts.count
    }

    private var totalNotes: Int {
        rangeCounts.values.reduce(0, +)
    }

    private var weeks: [HeatWeek] {
        let end = today
        let start = startDay
        let firstWeekday = calendar.firstWeekday
        let startWeekday = calendar.component(.weekday, from: start)
        let lead = (startWeekday - firstWeekday + 7) % 7
        guard var cursor = calendar.date(byAdding: .day, value: -lead, to: start) else { return [] }
        var result: [HeatWeek] = []
        var index = 0
        var lastMonth = -1
        while cursor <= end {
            var days: [Date?] = []
            var firstInRange: Date?
            for offset in 0..<7 {
                if let day = calendar.date(byAdding: .day, value: offset, to: cursor),
                   day >= start, day <= end {
                    days.append(day)
                    if firstInRange == nil { firstInRange = day }
                } else {
                    days.append(nil)
                }
            }
            var label: String?
            if let first = firstInRange {
                let month = calendar.component(.month, from: first)
                if month != lastMonth {
                    label = Self.monthFormatter.string(from: first)
                    lastMonth = month
                }
            }
            result.append(HeatWeek(id: index, days: days, monthLabel: label))
            index += 1
            guard let next = calendar.date(byAdding: .day, value: 7, to: cursor) else { break }
            cursor = next
        }
        return result
    }

    private var weekdayLabels: [String?] {
        let symbols = calendar.veryShortWeekdaySymbols
        let first = calendar.firstWeekday
        let order = (0..<7).map { ((first - 1 + $0) % 7) + 1 }
        return order.enumerated().map { row, weekday in
            if row == 1 || row == 3 || row == 5 {
                return symbols[weekday - 1]
            }
            return nil
        }
    }

    // MARK: - Body

    var body: some View {
        let weeks = self.weeks
        let counts = self.counts
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("年度热力图")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(activeDays) 天 · \(totalNotes) 条")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 4) {
                        monthHeaderRow(weeks: weeks)
                        HStack(alignment: .top, spacing: 4) {
                            weekdayColumn
                            HStack(spacing: cellSpacing) {
                                ForEach(weeks) { week in
                                    weekColumn(week, counts: counts)
                                        .id(week.id)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .onAppear {
                    if let last = weeks.last {
                        DispatchQueue.main.async {
                            proxy.scrollTo(last.id, anchor: .trailing)
                        }
                    }
                }
            }

            legendRow

            if let selectedDay {
                Text("\(Self.dayFormatter.string(from: selectedDay)) · \(dayDescription(counts[selectedDay] ?? 0))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Subviews

    private func monthHeaderRow(weeks: [HeatWeek]) -> some View {
        HStack(spacing: 4) {
            Color.clear
                .frame(width: weekdayColumnWidth, height: 12)
            HStack(spacing: cellSpacing) {
                ForEach(weeks) { week in
                    ZStack(alignment: .leading) {
                        if let label = week.monthLabel {
                            Text(label)
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                                .fixedSize()
                        }
                    }
                    .frame(width: cellSize, height: 12, alignment: .leading)
                }
            }
        }
    }

    private var weekdayColumn: some View {
        VStack(spacing: cellSpacing) {
            ForEach(Array(weekdayLabels.enumerated()), id: \.offset) { _, label in
                Text(label ?? " ")
                    .font(.system(size: 8))
                    .foregroundStyle(.secondary)
                    .frame(width: weekdayColumnWidth, height: cellSize)
            }
        }
    }

    private func weekColumn(_ week: HeatWeek, counts: [Date: Int]) -> some View {
        VStack(spacing: cellSpacing) {
            ForEach(Array(week.days.enumerated()), id: \.offset) { _, day in
                if let day {
                    heatCell(day, count: counts[day] ?? 0)
                } else {
                    Color.clear
                        .frame(width: cellSize, height: cellSize)
                }
            }
        }
    }

    private func heatCell(_ day: Date, count: Int) -> some View {
        let level = DayLevel(count: count)
        let isSelected = selectedDay == day
        return RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(level.color)
            .frame(width: cellSize, height: cellSize)
            .overlay(
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .stroke(isSelected ? Theme.accent : Color.clear, lineWidth: 1.5)
            )
            .contentShape(Rectangle())
            .onTapGesture {
                selectedDay = day
            }
    }

    private var legendRow: some View {
        HStack(spacing: 6) {
            Spacer()
            Text("少")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            ForEach(DayLevel.allCases, id: \.rawValue) { level in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(level.color)
                    .frame(width: cellSize, height: cellSize)
            }
            Text("多")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    private func dayDescription(_ count: Int) -> String {
        count == 0 ? L("这一天没有记录") : Lf("%lld 条笔记", count)
    }
}
