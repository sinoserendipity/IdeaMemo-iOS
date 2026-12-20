import Foundation

/// Generates and parses the Android-compatible HTML backup (`IdeaMemo.html` + `file/...`),
/// plus the per-note TXT export format.
enum HTMLBackup {
    struct ParsedFile {
        let src: String
        let kind: Attachment.Kind
    }

    struct ParsedNote {
        let title: String?
        let content: String
        let tags: [String]
        let createTime: Int64
        let files: [ParsedFile]
    }

    // MARK: - Formatters

    private static func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }

    private static let timeFormatter = makeFormatter("yyyy-MM-dd HH:mm:ss")
    private static let monthFormatter = makeFormatter("yyyy-MM")
    private static let dayFormatter = makeFormatter("yyyy-MM-dd")

    // MARK: - Paths / names

    /// Archive path used for an attachment inside both HTML and TXT backups:
    /// `file/yyyy-MM-dd/<noteId>/<fileName>`.
    static func attachmentPath(note: Note, attachment: Attachment) -> String {
        let dateDir = dayFormatter.string(from: Date(millis: note.createTime))
        return "file/\(dateDir)/\(note.id)/\(attachment.fileName)"
    }

    /// Resolves an `src` found in HTML against the HTML file's directory inside the archive.
    static func normalizeRelativePath(_ raw: String, relativeTo baseDir: String) -> String {
        var src = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let decoded = src.removingPercentEncoding {
            src = decoded
        }
        while src.hasPrefix("./") { src.removeFirst(2) }
        while src.hasPrefix("/") { src.removeFirst() }

        var parts: [String] = []
        if !baseDir.isEmpty, baseDir != "." {
            parts.append(contentsOf: baseDir.split(separator: "/").map(String.init))
        }
        for component in src.split(separator: "/") {
            let piece = String(component)
            if piece.isEmpty || piece == "." { continue }
            if piece == ".." {
                if !parts.isEmpty { parts.removeLast() }
                continue
            }
            parts.append(piece)
        }
        return parts.joined(separator: "/")
    }

    static func fileExtension(_ path: String, fallback: String) -> String {
        let ext = (path as NSString).pathExtension.lowercased()
        let allowed = ext.filter { $0.isLetter || $0.isNumber }
        guard !allowed.isEmpty, allowed.count <= 8 else { return fallback }
        return allowed
    }

    // MARK: - TXT export

    /// `yyyy/MM/dd HH:mm`, followed by optional `Title: ...`, then the raw content.
    static func txtContent(for note: Note) -> String {
        var output = DateText.markdown(note.createTime) + "\n"
        if let title = note.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            output += "Title: \(title)\n"
        }
        output += note.content
        return output
    }

    /// Mirrors the Android file naming: title (max 50 chars) or content snippet (20 chars),
    /// with illegal file name characters replaced by `_`.
    static func txtFileBaseName(for note: Note) -> String {
        let raw: String
        if let title = note.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            raw = String(title.prefix(50))
        } else {
            let snippet = String(note.content.prefix(20)).trimmingCharacters(in: .whitespacesAndNewlines)
            raw = snippet.isEmpty ? "note" : snippet
        }
        let invalid = CharacterSet(charactersIn: "\\/:*?\"<>|\r\n")
        let cleaned = raw.components(separatedBy: invalid).joined(separator: "_")
        return cleaned.isEmpty ? "note" : cleaned
    }

    // MARK: - HTML export

    static func html(notes: [Note], generatedAt: Date = Date()) -> String {
        let exportDate = dayFormatter.string(from: generatedAt)

        let dateOptions = Set(notes.map { monthFormatter.string(from: Date(millis: $0.createTime)) })
            .sorted(by: >)
            .map { "<option value=\"\(escape($0))\">\(escape($0))</option>" }
            .joined()

        let tagOptions = Set(notes.flatMap { $0.tags.map { TagParser.plain($0) } })
            .filter { !$0.isEmpty }
            .sorted()
            .map { "<option value=\"\(escape($0))\">#\(escape($0))</option>" }
            .joined()

        let memosHTML = notes.map { note -> String in
            let date = Date(millis: note.createTime)
            let timeStr = timeFormatter.string(from: date)
            let month = monthFormatter.string(from: date)
            let contentHTML = note.content
                .components(separatedBy: "\n")
                .map { "<p>\(escape($0))</p>" }
                .joined()
            let titleHTML: String
            if let title = note.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
                titleHTML = "<div class=\"title\">\(escape(title))</div>"
            } else {
                titleHTML = ""
            }
            let tagAttr = note.tags.map { TagParser.display($0) }.joined(separator: " ")
            let filesHTML = note.attachments
                .filter { $0.type == .image || $0.type == .audio }
                .map { attachment -> String in
                    let src = attachmentPath(note: note, attachment: attachment)
                    if attachment.type == .audio {
                        return "<audio controls preload=\"none\" src=\"\(escape(src))\"></audio>"
                    }
                    return "<img src=\"\(escape(src))\" alt=\"memo image\" />"
                }
                .joined()

            return """
    <div class="memo" data-date="\(month)" data-tags="\(escape(tagAttr))">
      <div class="time">\(timeStr)</div>
      \(titleHTML)
      <div class="content">\(contentHTML)</div>
      <div class="files">\(filesHTML)</div>
    </div>
"""
        }.joined(separator: "\n")

        return """
<!DOCTYPE html>
<html lang="zh-CN">
  <head>
    <meta http-equiv="Content-Type" content="text/html; charset=utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>IdeaMemo · 笔记导出</title>
    <style type="text/css">
      * { margin: 0; padding: 0; box-sizing: border-box; }
      body { background: #fafafa; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "Microsoft YaHei", sans-serif; }
      header, .memos { width: 600px; max-width: 94%; margin: 0 auto; }
      header .top { display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap; padding: 36px 0 20px; border-bottom: 1px solid #efefef; }
      header .user .name { color: #454545; font-size: 16px; font-weight: 600; }
      header .user .date { font-size: 12px; color: #9d9d9d; margin-top: 4px; }
      .filter { display: flex; align-items: center; gap: 8px; }
      .filter select { font-size: 13px; color: #666; background: #efefef; border: none; border-radius: 3px; padding: 8px 10px; outline: none; }
      .filter button { padding: 9px 12px; background: #30cf79; border-radius: 3px; color: #fff; font-size: 13px; border: none; cursor: pointer; }
      .memo { margin: 20px 0; background: #fff; padding: 20px; border-radius: 6px; word-wrap: break-word; }
      .memo:hover { box-shadow: 0px 2px 10px #dddddd; }
      .memo .time { color: #8d8d8d; font-size: 12px; }
      .memo .title { color: #454545; font-size: 16px; font-weight: 600; margin: 6px 0 2px; }
      .memo .content { color: #323232; font-size: 14px; }
      .memo .content p { line-height: 1.8; min-height: 20px; margin: 0; white-space: pre-wrap; }
      .memo .files img { max-width: 100%; border: 1px solid #e6e6e6; border-radius: 4px; margin: 6px 0; }
      .memo .files audio { display: block; width: 100%; margin: 6px 0; }
    </style>
  </head>
  <body>
    <header>
      <div class="top">
        <div class="user">
          <div class="name">IdeaMemo</div>
          <div class="date">于 \(escape(exportDate)) 导出 \(notes.count) 条 MEMO</div>
        </div>
        <div class="filter">
          <select id="date">
            <option value="">选择年月</option>
            \(dateOptions)
          </select>
          <select id="tag">
            <option value="">选择标签</option>
            \(tagOptions)
          </select>
          <button id="filter-btn" type="button">筛选</button>
        </div>
      </div>
    </header>
    <div class="memos">
\(memosHTML)
    </div>
    <script>
      (function () {
        var btn = document.getElementById("filter-btn");
        if (!btn) { return; }
        btn.addEventListener("click", function () {
          var dateVal = document.getElementById("date").value;
          var tagVal = document.getElementById("tag").value;
          var memos = document.querySelectorAll(".memo");
          for (var i = 0; i < memos.length; i++) {
            var memo = memos[i];
            var memoDate = memo.getAttribute("data-date") || "";
            var memoTags = memo.getAttribute("data-tags") || "";
            var contentEl = memo.querySelector(".content");
            var contentText = contentEl ? contentEl.innerText : "";
            var isDateMatch = !dateVal || memoDate === dateVal;
            var isTagMatch = !tagVal || memoTags.indexOf(tagVal) !== -1 || contentText.indexOf(tagVal) !== -1;
            memo.style.display = (isDateMatch && isTagMatch) ? "block" : "none";
          }
        });
      })();
    </script>
  </body>
</html>
"""
    }

    // MARK: - HTML parsing

    private static let divTokenRegex = try! NSRegularExpression(
        pattern: "<(/?)div\\b([^>]*)>",
        options: [.caseInsensitive]
    )
    private static let paragraphRegex = try! NSRegularExpression(
        pattern: "<p\\b[^>]*>([\\s\\S]*?)</p>",
        options: [.caseInsensitive]
    )
    private static let mediaRegex = try! NSRegularExpression(
        pattern: "<(img|audio)\\b[^>]*?\\bsrc\\s*=\\s*[\"']([^\"']+)[\"'][^>]*>",
        options: [.caseInsensitive]
    )
    private static let entityRegex = try! NSRegularExpression(
        pattern: "&(#x?[0-9a-fA-F]+|[a-zA-Z]+);"
    )

    /// Parses every `<div class="memo">` block produced by the Android app or `html(notes:)`.
    static func parse(html: String) -> [ParsedNote] {
        let ns = html as NSString
        let tokens = divTokenRegex.matches(in: html, range: NSRange(location: 0, length: ns.length))
        var stack: [(isMemo: Bool, attrs: String, contentStart: Int)] = []
        var notes: [ParsedNote] = []

        for token in tokens {
            let isClosing = ns.substring(with: token.range(at: 1)) == "/"
            if !isClosing {
                let attrs = ns.substring(with: token.range(at: 2))
                let classes = attribute("class", in: attrs)?.components(separatedBy: .whitespacesAndNewlines) ?? []
                let isMemo = classes.contains("memo")
                stack.append((isMemo, attrs, token.range.location + token.range.length))
            } else {
                guard let top = stack.popLast() else { continue }
                if top.isMemo {
                    let end = token.range.location
                    guard end >= top.contentStart else { continue }
                    let inner = ns.substring(with: NSRange(location: top.contentStart, length: end - top.contentStart))
                    notes.append(parseMemo(openAttrs: top.attrs, inner: inner))
                }
            }
        }
        return notes
    }

    private static func parseMemo(openAttrs: String, inner: String) -> ParsedNote {
        let timeText = divInner(className: "time", in: inner).map { plainText(fromHTML: $0) } ?? ""
        let createTime = ImportParser.parseTime(timeText) ?? Date.nowMillis

        var title: String?
        if let rawTitle = divInner(className: "title", in: inner) {
            let value = plainText(fromHTML: rawTitle).trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { title = value }
        }

        let content: String
        if let contentHTML = divInner(className: "content", in: inner) {
            let ns = contentHTML as NSString
            let paragraphs = paragraphRegex.matches(in: contentHTML, range: NSRange(location: 0, length: ns.length))
            if paragraphs.isEmpty {
                content = plainText(fromHTML: contentHTML).trimmingCharacters(in: .newlines)
            } else {
                content = paragraphs
                    .map { plainText(fromHTML: ns.substring(with: $0.range(at: 1))) }
                    .joined(separator: "\n")
            }
        } else {
            content = ""
        }

        var files: [ParsedFile] = []
        if let filesHTML = divInner(className: "files", in: inner) {
            let ns = filesHTML as NSString
            for match in mediaRegex.matches(in: filesHTML, range: NSRange(location: 0, length: ns.length)) {
                let tag = ns.substring(with: match.range(at: 1)).lowercased()
                let src = unescape(ns.substring(with: match.range(at: 2)))
                files.append(ParsedFile(src: src, kind: tag == "audio" ? .audio : .image))
            }
        }

        var tags: [String] = []
        if let rawTags = attribute("data-tags", in: openAttrs) {
            for token in rawTags.components(separatedBy: .whitespacesAndNewlines) where token.hasPrefix("#") {
                for tag in TagParser.tags(in: token) where !tags.contains(tag) {
                    tags.append(tag)
                }
            }
        }

        return ParsedNote(title: title, content: content, tags: tags, createTime: createTime, files: files)
    }

    /// Returns the inner HTML of the first `<div class="... className ...">`.
    private static func divInner(className: String, in html: String) -> String? {
        let pattern = "<div\\b[^>]*\\bclass\\s*=\\s*[\"'][^\"']*\\b\(className)\\b[^\"']*[\"'][^>]*>([\\s\\S]*?)</div>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = html as NSString
        guard let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: match.range(at: 1))
    }

    private static func attribute(_ name: String, in attrs: String) -> String? {
        let pattern = "(?:^|\\s)" + NSRegularExpression.escapedPattern(for: name)
            + "\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = attrs as NSString
        guard let match = regex.firstMatch(in: attrs, range: NSRange(location: 0, length: ns.length)) else { return nil }
        for group in 1...3 {
            let range = match.range(at: group)
            if range.location != NSNotFound {
                return ns.substring(with: range)
            }
        }
        return nil
    }

    private static func plainText(fromHTML fragment: String) -> String {
        var text = fragment
        if let brRegex = try? NSRegularExpression(pattern: "<br\\s*/?>", options: [.caseInsensitive]) {
            let ns = text as NSString
            text = brRegex.stringByReplacingMatches(
                in: text,
                range: NSRange(location: 0, length: ns.length),
                withTemplate: "\n"
            )
        }
        if let tagRegex = try? NSRegularExpression(pattern: "<[^>]+>", options: [.caseInsensitive]) {
            let ns = text as NSString
            text = tagRegex.stringByReplacingMatches(
                in: text,
                range: NSRange(location: 0, length: ns.length),
                withTemplate: ""
            )
        }
        return unescape(text)
    }

    // MARK: - Entities

    static func escape(_ text: String) -> String {
        var output = ""
        output.reserveCapacity(text.count)
        for character in text {
            switch character {
            case "&": output += "&amp;"
            case "<": output += "&lt;"
            case ">": output += "&gt;"
            case "\"": output += "&quot;"
            case "'": output += "&#39;"
            default: output.append(character)
            }
        }
        return output
    }

    static func unescape(_ text: String) -> String {
        guard text.contains("&") else { return text }
        let ns = text as NSString
        let matches = entityRegex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }
        var output = ""
        var cursor = 0
        for match in matches {
            output += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            let body = ns.substring(with: match.range(at: 1))
            if body.hasPrefix("#x") || body.hasPrefix("#X") {
                if let value = UInt32(body.dropFirst(2), radix: 16), let scalar = UnicodeScalar(value) {
                    output.unicodeScalars.append(scalar)
                } else {
                    output += ns.substring(with: match.range)
                }
            } else if body.hasPrefix("#") {
                if let value = UInt32(body.dropFirst(1)), let scalar = UnicodeScalar(value) {
                    output.unicodeScalars.append(scalar)
                } else {
                    output += ns.substring(with: match.range)
                }
            } else {
                switch body.lowercased() {
                case "amp": output += "&"
                case "lt": output += "<"
                case "gt": output += ">"
                case "quot": output += "\""
                case "apos": output += "'"
                case "nbsp": output += " "
                default: output += ns.substring(with: match.range)
                }
            }
            cursor = match.range.location + match.range.length
        }
        output += ns.substring(from: cursor)
        return output
    }
}
