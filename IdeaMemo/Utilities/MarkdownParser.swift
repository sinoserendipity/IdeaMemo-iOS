import Foundation

/// Block level markdown model rendered by `MarkdownView`.
enum MarkdownBlock {
    case heading(level: Int, text: String)
    case paragraph(String)
    case bullet(String)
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
    /// (mirrors the Android app's "auto link" switch).
    static func inline(_ text: String, autoLink: Bool = true) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let attributed: AttributedString
        if let parsed = try? AttributedString(markdown: text, options: options) {
            attributed = parsed
        } else {
            attributed = AttributedString(text)
        }
        return autoLink ? linkifying(attributed) : attributed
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
