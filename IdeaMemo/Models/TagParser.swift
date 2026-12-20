import Foundation

/// Tag extraction that mirrors the Android `TopicUtils`:
/// `#` followed by CJK / letters / digits / `/`, hierarchical tags `#A/B/C`
/// produce `#A`, `#A/B` and `#A/B/C`.
enum TagParser {
    /// ICU regex, identical character class to the Android implementation.
    static let pattern = "#[\\u4e00-\\u9fa5a-zA-Z0-9/]+"
    static let regex = try! NSRegularExpression(pattern: pattern)

    static func tags(in text: String) -> [String] {
        var result: [String] = []
        var seen = Set<String>()
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        for match in regex.matches(in: text, range: full) {
            let token = ns.substring(with: match.range).trimmingCharacters(in: .whitespaces)
            guard token.count > 1 else { continue }
            if token.contains("/") {
                let parts = token.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
                var current = ""
                for (index, part) in parts.enumerated() {
                    current = index == 0 ? part : current + "/" + part
                    if current.count > 1 && current != "#" && seen.insert(current).inserted {
                        result.append(current)
                    }
                }
            } else if seen.insert(token).inserted {
                result.append(token)
            }
        }
        return result
    }

    /// "#灵感" -> "灵感"
    static func plain(_ tag: String) -> String {
        tag.hasPrefix("#") ? String(tag.dropFirst()) : tag
    }

    /// "灵感" -> "#灵感" (already prefixed values are returned as-is)
    static func display(_ tag: String) -> String {
        tag.hasPrefix("#") ? tag : "#" + tag
    }

    /// Mirrors Android's `String.withDefaultTag`: prepends `#defaultTag` when the text
    /// contains no `#tag` at all. Keeps existing tags untouched; blank text becomes `"#tag "`.
    static func applyingDefaultTag(_ text: String, defaultTag: String) -> String {
        var normalized = defaultTag.trimmingCharacters(in: .whitespacesAndNewlines)
        while normalized.hasPrefix("#") {
            normalized.removeFirst()
        }
        normalized = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized = normalized.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !normalized.isEmpty else { return text }

        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        if regex.firstMatch(in: text, range: full) != nil { return text }

        let token = "#" + normalized
        if text.range(of: token, options: .caseInsensitive) != nil { return text }

        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return token + " "
        }
        return token + " " + text
    }

    /// Rewrites every token matching `old` (and its children `old/...`) inside `text`.
    static func replacingTag(in text: String, old: String, new: String) -> String {
        let oldBase = plain(old)
        let newBase = plain(new)
        guard !oldBase.isEmpty, !newBase.isEmpty, oldBase != newBase else { return text }
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        var output = ""
        var cursor = 0
        for match in regex.matches(in: text, range: full) {
            let token = ns.substring(with: match.range)
            let stripped = plain(token)
            var replacement = token
            if stripped == oldBase {
                replacement = "#" + newBase
            } else if stripped.hasPrefix(oldBase + "/") {
                replacement = "#" + newBase + String(stripped.dropFirst(oldBase.count))
            }
            output += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            output += replacement
            cursor = match.range.location + match.range.length
        }
        output += ns.substring(from: cursor)
        return output
    }

    /// Removes every token matching `base` (and its children) from `text`.
    static func removingTag(in text: String, tag base: String) -> String {
        let baseValue = plain(base)
        guard !baseValue.isEmpty else { return text }
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        var output = ""
        var cursor = 0
        for match in regex.matches(in: text, range: full) {
            let token = ns.substring(with: match.range)
            let stripped = plain(token)
            let matches = stripped == baseValue || stripped.hasPrefix(baseValue + "/")
            output += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            if !matches {
                output += token
            }
            cursor = match.range.location + match.range.length
        }
        output += ns.substring(from: cursor)
        return output
    }
}
