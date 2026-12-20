import Foundation

enum DateText {
    private static func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }

    static let fullFormatter = makeFormatter("yyyy-MM-dd HH:mm")
    static let markdownFormatter = makeFormatter("yyyy/MM/dd HH:mm")
    static let dayFormatter = makeFormatter("yyyy-MM-dd")
    static let slashDayFormatter = makeFormatter("yyyy/MM/dd")
    static let compactDayFormatter = makeFormatter("yyyyMMdd")
    static let yearFormatter = makeFormatter("yyyy")
    static let monthFormatter = makeFormatter("MM")
    static let timeFormatter = makeFormatter("HH:mm")
    static let monthDayFormatter = makeFormatter("MM-dd HH:mm")

    /// "2026-12-19 13:14"
    static func full(_ millis: Int64) -> String {
        fullFormatter.string(from: Date(millis: millis))
    }

    /// "2026/12/19" — same day format the Android app uses in `Long.toDate()` (AI prompt source).
    static func slashDay(_ millis: Int64) -> String {
        slashDayFormatter.string(from: Date(millis: millis))
    }

    /// "2026/12/19 13:14" — same format the Android app writes in Markdown export headers.
    static func markdown(_ millis: Int64) -> String {
        markdownFormatter.string(from: Date(millis: millis))
    }

    /// "2026-12-19"
    static func day(_ millis: Int64) -> String {
        dayFormatter.string(from: Date(millis: millis))
    }

    /// "2026" — used by the year filter on the tag page.
    static func year(_ millis: Int64) -> String {
        yearFormatter.string(from: Date(millis: millis))
    }

    /// "12" — used by the month filter inside a year.
    static func month(_ millis: Int64) -> String {
        monthFormatter.string(from: Date(millis: millis))
    }

    /// "20261219" — used by the date range page title.
    static func compactDay(_ millis: Int64) -> String {
        compactDayFormatter.string(from: Date(millis: millis))
    }

    /// "今天 13:14" / "昨天 09:30" / "12-18 20:00" / "2025-11-01"
    static func relative(_ millis: Int64) -> String {
        let date = Date(millis: millis)
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return L("今天 ") + timeFormatter.string(from: date)
        }
        if calendar.isDateInYesterday(date) {
            return L("昨天 ") + timeFormatter.string(from: date)
        }
        if calendar.component(.year, from: date) == calendar.component(.year, from: Date()) {
            return monthDayFormatter.string(from: date)
        }
        return dayFormatter.string(from: date)
    }
}
