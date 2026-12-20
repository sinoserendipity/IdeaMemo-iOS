import Foundation

/// Block level markdown model rendered by `MarkdownView`.
enum MarkdownBlock {
    case heading(level: Int, text: String)
    case paragraph(String)
    case bullet(String)
    case checkbox(checked: Bool, text: String)
    case ordered(marker: String, text: String)
    case quote(String)
    case code(String)
    case divider
}

/// A deliberately small markdown parser (headings, lists, quotes, fenced code, rules, paragraphs).
/// Inline styling (bold / italic / links / inline code / strikethrough) is delegated to
/// `AttributedString(markdown:)`, so no third-party dependency is required.
enum MarkdownParser {
    static func parse(_ text: String) -> [MarkdownBlock] {
        let lines = text.components(separatedBy: "\n")
        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var codeLines: [String] = []
        var inCode = false

        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            blocks.append(.paragraph(paragraph.joined(separator: "\n")))
            paragraph.removeAll()
        }

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                if inCode {
                    blocks.append(.code(codeLines.joined(separator: "\n")))
                    codeLines.removeAll()
                    inCode = false
                } else {
                    flushParagraph()
                    inCode = true
                }
                continue
            }

            if inCode {
                codeLines.append(rawLine)
                continue
            }

            if trimmed.isEmpty {
                flushParagraph()
                continue
            }

            if let heading = headingBlock(trimmed) {
                flushParagraph()
                blocks.append(heading)
                continue
            }

            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                flushParagraph()
                blocks.append(.divider)
                continue
            }

            if trimmed == ">" || trimmed.hasPrefix("> ") {
                flushParagraph()
                let body = trimmed == ">" ? "" : String(trimmed.dropFirst(2))
                blocks.append(.quote(body))
                continue
            }

            if let checkbox = checkboxBlock(trimmed) {
                flushParagraph()
                blocks.append(checkbox)
                continue
            }

            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") {
                flushParagraph()
                blocks.append(.bullet(String(trimmed.dropFirst(2))))
                continue
            }

            if let ordered = orderedItem(trimmed) {
                flushParagraph()
                blocks.append(.ordered(marker: ordered.0, text: ordered.1))
                continue
            }

            paragraph.append(trimmed)
        }

        if inCode {
            blocks.append(.code(codeLines.joined(separator: "\n")))
        }
        flushParagraph()
        return blocks
    }

    private static func headingBlock(_ line: String) -> MarkdownBlock? {
        var level = 0
        for character in line {
            if character == "#" {
                level += 1
            } else {
                break
            }
        }
        guard (1...6).contains(level) else { return nil }
        let rest = String(line.dropFirst(level))
        guard rest.hasPrefix(" ") else { return nil }
        return .heading(level: level, text: rest.trimmingCharacters(in: .whitespaces))
    }

    /// Recognises `- [ ] text` / `- [x] text` (also `*` / `+` markers) as a task item.
    private static func checkboxBlock(_ line: String) -> MarkdownBlock? {
        let lowered = line.lowercased()
        for marker in ["- ", "* ", "+ "] where lowered.hasPrefix(marker) {
            let rest = String(line.dropFirst(marker.count))
            let restLowered = rest.lowercased()
            let checked: Bool
            let body: String
            if restLowered.hasPrefix("[ ]") {
                checked = false
                body = String(rest.dropFirst(3))
            } else if restLowered.hasPrefix("[x]") {
                checked = true
                body = String(rest.dropFirst(3))
            } else {
                continue
            }
            if body.isEmpty || body.hasPrefix(" ") {
                return .checkbox(checked: checked, text: body.trimmingCharacters(in: .whitespaces))
            }
        }
        return nil
    }

    /// Recognises `12. text` and returns ("12.", "text").
    private static func orderedItem(_ line: String) -> (String, String)? {
        var index = line.startIndex
        var digits = ""
        while index < line.endIndex, line[index].isNumber {
            digits.append(line[index])
            index = line.index(after: index)
        }
        guard !digits.isEmpty, index < line.endIndex, line[index] == "." else { return nil }
        let afterDot = line.index(after: index)
        guard afterDot < line.endIndex, line[afterDot] == " " else { return nil }
        let rest = line[line.index(after: afterDot)...]
        return (digits + ".", String(rest))
    }

    /// Inline markdown -> AttributedString. Falls back to plain text on parse failure.
    /// When `autoLink` is true, bare URLs / e-mails / phone numbers become tappable links
    /// (mirrors the Android app's "auto link" switch). When `tagLinks` is true, `#tag`
    /// tokens become links with the custom `ideamemo-tag://` scheme so views can route them.
    static func inline(_ text: String, autoLink: Bool = true, tagLinks: Bool = false) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let attributed: AttributedString
        if let parsed = try? AttributedString(markdown: text, options: options) {
            attributed = parsed
        } else {
            attributed = AttributedString(text)
        }
        var result = autoLink ? linkifying(attributed) : attributed
        if tagLinks {
            result = linkifyingTags(result)
        }
        return result
    }

    /// Custom scheme used for tappable `#tag` links inside rendered markdown.
    static let tagLinkScheme = "ideamemo-tag"

    private static func linkifyingTags(_ attributed: AttributedString) -> AttributedString {
        var result = attributed
        let plain = String(result.characters)
        let ns = plain as NSString
        let matches = TagParser.regex.matches(in: plain, range: NSRange(location: 0, length: ns.length))
        for match in matches {
            let token = ns.substring(with: match.range)
            guard token.count > 1,
                  let swiftRange = Range(match.range, in: plain),
                  let lower = AttributedString.Index(swiftRange.lowerBound, within: result),
                  let upper = AttributedString.Index(swiftRange.upperBound, within: result) else { continue }
            let range = lower..<upper
            // Keep explicit markdown links and auto-detected URLs untouched.
            if result[range].link != nil { continue }
            var components = URLComponents()
            components.scheme = tagLinkScheme
            components.host = "open"
            components.queryItems = [URLQueryItem(name: "tag", value: token)]
            if let url = components.url {
                result[range].link = url
            }
        }
        return result
    }

    /// Detects bare links in the rendered text and adds `.link` attributes to them.
    private static func linkifying(_ attributed: AttributedString) -> AttributedString {
        var result = attributed
        let plain = String(result.characters)
        guard !plain.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return result
        }
        let ns = plain as NSString
        let matches = detector.matches(in: plain, options: [], range: NSRange(location: 0, length: ns.length))
        for match in matches {
            guard let url = match.url,
                  let swiftRange = Range(match.range, in: plain),
                  let lower = AttributedString.Index(swiftRange.lowerBound, within: result),
                  let upper = AttributedString.Index(swiftRange.upperBound, within: result) else { continue }
            let range = lower..<upper
            // Keep links already produced by markdown syntax (`[title](url)`).
            if result[range].link == nil {
                result[range].link = url
            }
        }
        return result
    }
}
