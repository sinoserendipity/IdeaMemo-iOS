import Foundation

/// Aggregated statistics shown on the "统计分析" page. Mirrors Android `StatisticsPage.kt`
/// (`NoteStats` / `YearlyStats` / `MonthlyStats`) including its quirks (e.g. the "熬夜修仙记录"
/// picks the latest late-night note by hour score, weekly bars are oldest -> today).
struct StatisticsSnapshot {
    struct TagCount: Identifiable {
        let tag: String
        let count: Int
        var id: String { tag }
    }

    struct DayActivity: Identifiable {
        let id: String
        let label: String
        let count: Int
    }

    struct YearlyStats {
        let year: Int
        let totalNotes: Int
        let activeDays: Int
        let maxNoteChars: Int
        let minNoteChars: Int
        let maxDayNotes: Int
        let maxDayChars: Int
        /// 1...12, or -1 when there are no notes this year.
        let busiestMonth: Int
        /// "MM-dd" or "N/A".
        let busiestDay: String
        /// "HH:mm" or "N/A".
        let latestNoteTime: String
        let morningNotes: Int
        let afternoonNotes: Int
        let nightNotes: Int
    }

    struct MonthlyStats {
        let month: Int
        let totalNotes: Int
        let activeDays: Int
        let maxNoteChars: Int
        let minNoteChars: Int
        let maxDayNotes: Int
        let maxDayChars: Int
        /// "dd日" or "N/A".
        let busiestDay: String
        let charCount: Int
    }

    let totalNotes: Int
    let totalChars: Int
    let totalTags: Int
    let totalAttachments: Int
    let commentCount: Int
    let pinnedCount: Int
    let topTags: [TagCount]
    let weeklyActivity: [DayActivity]
    let yearly: YearlyStats
    let monthly: MonthlyStats
    let firstNoteDateText: String
    let daysPassed: Int

    // MARK: - Formatters

    private static func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = format
        return formatter
    }

    private static let dayKey = makeFormatter("yyyy-MM-dd")
    private static let monthDayKey = makeFormatter("MM-dd")
    private static let dayOfMonthKey = makeFormatter("dd")
    private static let weekLabel = makeFormatter("M/d")
    private static let timeLabel = makeFormatter("HH:mm")

    private static let zhLongDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateStyle = .long
        formatter.timeStyle = .none
        return formatter
    }()

    private static let enLongDate = makeFormatter("MMMM d, yyyy")

    private static func longDateText(_ date: Date) -> String {
        if L10n.isEnglish {
            return enLongDate.string(from: date)
        }
        return zhLongDate.string(from: date)
    }

    private static func charCount(_ note: Note) -> Int {
        (note.title?.count ?? 0) + note.content.count
    }

    private static func busiest(_ map: [String: Int]) -> String? {
        map.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.key < rhs.key
        }.first?.key
    }

    // MARK: - Init

    init(notes: [Note], now: Date = Date()) {
        let calendar = Calendar.current
        let nowMillis = Int64((now.timeIntervalSince1970 * 1000).rounded())

        // Overview
        let totalNotes = notes.count
        let totalChars = notes.reduce(0) { $0 + Self.charCount($1) }
        let totalAttachments = notes.reduce(0) { $0 + $1.attachments.count }
        let commentCount = notes.reduce(0) { $0 + $1.comments.count }
        let pinnedCount = notes.filter { $0.isPinned }.count

        // Tag distribution (top 5)
        var tagCounts: [String: Int] = [:]
        for note in notes {
            for tag in note.tags {
                tagCounts[tag, default: 0] += 1
            }
        }
        let topTags = Array(
            tagCounts.map { TagCount(tag: $0.key, count: $0.value) }
                .sorted { lhs, rhs in
                    if lhs.count != rhs.count { return lhs.count > rhs.count }
                    return lhs.tag < rhs.tag
                }
                .prefix(5)
        )

        // Per-day counts for the weekly chart
        var dayNotes: [String: Int] = [:]
        for note in notes {
            let key = Self.dayKey.string(from: Date(millis: note.createTime))
            dayNotes[key, default: 0] += 1
        }
        var weekly: [DayActivity] = []
        let today = calendar.startOfDay(for: now)
        for offset in stride(from: 6, through: 0, by: -1) {
            let day = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
            let key = Self.dayKey.string(from: day)
            let label = Self.weekLabel.string(from: day)
            weekly.append(DayActivity(id: key, label: label, count: dayNotes[key] ?? 0))
        }

        // Yearly analysis (current year)
        let thisYear = calendar.component(.year, from: now)
        let thisMonth = calendar.component(.month, from: now)
        let yearlyNotes = notes.filter {
            calendar.component(.year, from: Date(millis: $0.createTime)) == thisYear
        }

        var monthCounts: [Int: Int] = [:]
        var yearDayCounts: [String: Int] = [:]
        var yearDayChars: [String: Int] = [:]
        var hourCounts: [Int: Int] = [:]
        var maxNoteChars = 0
        var minNoteChars = yearlyNotes.isEmpty ? 0 : Int.max
        var latestNightMillis: Int64 = 0
        var latestNightScore = -1

        for note in yearlyNotes {
            let date = Date(millis: note.createTime)
            let chars = Self.charCount(note)
            maxNoteChars = max(maxNoteChars, chars)
            minNoteChars = min(minNoteChars, chars)

            let month = calendar.component(.month, from: date)
            let day = Self.monthDayKey.string(from: date)
            let hour = calendar.component(.hour, from: date)

            monthCounts[month, default: 0] += 1
            yearDayCounts[day, default: 0] += 1
            yearDayChars[day, default: 0] += chars
            hourCounts[hour, default: 0] += 1

            // Late-night score: 22 -> 22, 23 -> 23, 00 -> 24 ... 05 -> 29
            let score = hour < 6 ? hour + 24 : hour
            if score >= 22 && score > latestNightScore {
                latestNightScore = score
                latestNightMillis = note.createTime
            }
        }
        if minNoteChars == Int.max { minNoteChars = 0 }

        let busiestMonth = monthCounts.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.key < rhs.key
        }.first?.key ?? -1
        let busiestDay = Self.busiest(yearDayCounts) ?? "N/A"
        let maxDayNotes = yearDayCounts.values.max() ?? 0
        let maxDayChars = yearDayChars.values.max() ?? 0

        var morningNotes = 0
        var afternoonNotes = 0
        var nightNotes = 0
        for (hour, count) in hourCounts {
            if hour >= 5 && hour <= 11 {
                morningNotes += count
            } else if hour >= 12 && hour <= 18 {
                afternoonNotes += count
            } else {
                nightNotes += count
            }
        }
        let latestNoteTime = latestNightMillis > 0
            ? Self.timeLabel.string(from: Date(millis: latestNightMillis))
            : "N/A"

        let yearly = YearlyStats(
            year: thisYear,
            totalNotes: yearlyNotes.count,
            activeDays: yearDayCounts.count,
            maxNoteChars: maxNoteChars,
            minNoteChars: minNoteChars,
            maxDayNotes: maxDayNotes,
            maxDayChars: maxDayChars,
            busiestMonth: busiestMonth,
            busiestDay: busiestDay,
            latestNoteTime: latestNoteTime,
            morningNotes: morningNotes,
            afternoonNotes: afternoonNotes,
            nightNotes: nightNotes
        )

        // Monthly analysis (current month of the current year)
        let monthlyNotes = yearlyNotes.filter {
            calendar.component(.month, from: Date(millis: $0.createTime)) == thisMonth
        }
        let monthlyChars = monthlyNotes.reduce(0) { $0 + Self.charCount($1) }
        var monthDayCounts: [String: Int] = [:]
        var monthDayChars: [String: Int] = [:]
        var monthMaxNote = 0
        var monthMinNote = monthlyNotes.isEmpty ? 0 : Int.max
        for note in monthlyNotes {
            let date = Date(millis: note.createTime)
            let chars = Self.charCount(note)
            monthMaxNote = max(monthMaxNote, chars)
            monthMinNote = min(monthMinNote, chars)
            let day = Self.dayOfMonthKey.string(from: date)
            monthDayCounts[day, default: 0] += 1
            monthDayChars[day, default: 0] += chars
        }
        if monthMinNote == Int.max { monthMinNote = 0 }
        let monthlyBusiestDay: String
        if let day = Self.busiest(monthDayCounts) {
            monthlyBusiestDay = "\(day)日"
        } else {
            monthlyBusiestDay = "N/A"
        }
        let monthly = MonthlyStats(
            month: thisMonth,
            totalNotes: monthlyNotes.count,
            activeDays: monthDayCounts.count,
            maxNoteChars: monthMaxNote,
            minNoteChars: monthMinNote,
            maxDayNotes: monthDayCounts.values.max() ?? 0,
            maxDayChars: monthDayChars.values.max() ?? 0,
            busiestDay: monthlyBusiestDay,
            charCount: monthlyChars
        )

        // Poetic header
        let firstMillis = notes.map(\.createTime).min() ?? nowMillis
        let firstDate = Date(millis: firstMillis)
        let firstNoteDateText = Self.longDateText(firstDate)
        let daysPassed = max(0, Int(now.timeIntervalSince(firstDate) / 86400))

        self.totalNotes = totalNotes
        self.totalChars = totalChars
        self.totalTags = tagCounts.count
        self.totalAttachments = totalAttachments
        self.commentCount = commentCount
        self.pinnedCount = pinnedCount
        self.topTags = topTags
        self.weeklyActivity = weekly
        self.yearly = yearly
        self.monthly = monthly
        self.firstNoteDateText = firstNoteDateText
        self.daysPassed = daysPassed
    }
}
