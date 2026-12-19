import Foundation

/// Parses Markdown / TXT files using the same rules as the Android `BackUp.importFromMarkdownOrText`.
///
/// * Markdown exports contain one `### yyyy/MM/dd HH:mm` header per note and an optional
///   `<!-- title: ... -->` line right after it.
/// * TXT exports start with a timestamp line, followed by an optional `Title: ...` line.
/// * Any other file is imported as a single note (a leading `# ` heading becomes the title).
enum ImportParser {
    struct Item {
        var title: String?
        var content: String
        var tags: [String]
        var createTime: Int64
    }

    private static let headerRegex = try! NSRegularExpression(
        pattern: "(?m)^###\\s+(\\d{4}[/-]\\d{2}[/-]\\d{2} \\d{2}:\\d{2}(?::\\d{2})?)\\s*$"
    )
    private static let titleRegex = try! NSRegularExpression(
        pattern: "(?m)^<!--\\s*title:\\s*(.*?)\\s*-->\\s*\\n?"
    )

    static func parse(text: String, fileName: String) -> [Item] {
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        let headers = headerRegex.matches(in: text, range: full)
        if headers.isEmpty {
            let single = parseSingle(text: text, fileName: fileName)
            return [single]
        }

        var items: [Item] = []
        for (index, header) in headers.enumerated() {
            let bodyStart = header.range.location + header.range.length
            let bodyEnd = index + 1 < headers.count ? headers[index + 1].range.location : ns.length
            guard bodyEnd >= bodyStart else { continue }

            let rawBody = ns.substring(with: NSRange(location: bodyStart, length: bodyEnd - bodyStart))
            let body = rawBody.trimmingCharacters(in: CharacterSet.newlines)
            let dateString = ns.substring(with: header.range(at: 1))
            let createTime = parseTime(dateString) ?? Date.nowMillis

            var title: String? = nil
            var content = body
            let bodyNS = body as NSString
            if let match = titleRegex.firstMatch(in: body, range: NSRange(location: 0, length: bodyNS.length)) {
                let rawTitle = bodyNS.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                title = rawTitle.isEmpty ? nil : rawTitle
                content = bodyNS.replacingCharacters(in: match.range, with: "")
                    .trimmingCharacters(in: CharacterSet.newlines)
            }

            if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title == nil {
                continue
            }
            items.append(Item(title: title, content: content, tags: TagParser.tags(in: content), createTime: createTime))
        }
        return items
    }

    static func parseSingle(text: String, fileName: String) -> Item {
        var lines = text.trimmingCharacters(in: CharacterSet.newlines).components(separatedBy: "\n")
        var createTime = Date.nowMillis
        var title: String? = nil
        let lower = fileName.lowercased()
        let isMarkdown = lower.hasSuffix(".md") || lower.hasSuffix(".markdown")

        if let first = lines.first, let parsed = parseTime(first.trimmingCharacters(in: .whitespaces)) {
            createTime = parsed
            lines.removeFirst()
        }
        if let first = lines.first, first.hasPrefix("Title: ") {
            let value = String(first.dropFirst("Title: ".count)).trimmingCharacters(in: .whitespaces)
            if !value.isEmpty { title = value }
            lines.removeFirst()
        }
        if title == nil, isMarkdown, let first = lines.first, first.hasPrefix("# ") {
            let value = String(first.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            if !value.isEmpty { title = value }
            lines.removeFirst()
        }

        let content = lines.joined(separator: "\n").trimmingCharacters(in: CharacterSet.newlines)
        return Item(title: title, content: content, tags: TagParser.tags(in: content), createTime: createTime)
    }

    /// Accepts `yyyy/MM/dd HH:mm`, `yyyy/MM/dd HH:mm:ss`, `yyyy-MM-dd HH:mm`, `yyyy-MM-dd HH:mm:ss`.
    static func parseTime(_ raw: String) -> Int64? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        let patterns = [
            "yyyy/MM/dd HH:mm",
            "yyyy/MM/dd HH:mm:ss",
            "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd HH:mm:ss"
        ]
        for pattern in patterns {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone.current
            formatter.dateFormat = pattern
            formatter.isLenient = false
            if let date = formatter.date(from: value), formatter.string(from: date) == value {
                return Int64((date.timeIntervalSince1970 * 1000).rounded())
            }
        }
        return nil
    }
}
