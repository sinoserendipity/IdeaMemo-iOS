import SwiftUI

/// Highlights case-insensitive occurrences of a search keyword inside an `AttributedString`
/// (mirrors Android's search highlight in `NoteCard`).
enum SearchHighlight {
    /// Returns a copy of `attributed` where every occurrence of `query` is tinted with `color`.
    static func apply(to attributed: AttributedString, query: String, color: Color = Theme.accent) -> AttributedString {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return attributed }
        var result = attributed
        let plain = String(result.characters)
        let ns = plain as NSString
        guard ns.length > 0 else { return result }
        var searchRange = NSRange(location: 0, length: ns.length)
        while searchRange.length > 0 {
            let found = ns.range(of: keyword, options: [.caseInsensitive], range: searchRange)
            if found.location == NSNotFound { break }
            if let swiftRange = Range(found, in: plain),
               let lower = AttributedString.Index(swiftRange.lowerBound, within: result),
               let upper = AttributedString.Index(swiftRange.upperBound, within: result) {
                result[lower..<upper].foregroundColor = color
            }
            let next = found.location + max(found.length, 1)
            if next >= ns.length { break }
            searchRange = NSRange(location: next, length: ns.length - next)
        }
        return result
    }

    /// Convenience for plain-text titles: highlights matches and leaves the rest untouched.
    static func plain(_ text: String, query: String, color: Color = Theme.accent) -> AttributedString {
        apply(to: AttributedString(text), query: query, color: color)
    }
}
