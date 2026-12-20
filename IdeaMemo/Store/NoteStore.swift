import Foundation
import Observation
import UIKit
import AVFoundation

/// Single source of truth for notes. Data is persisted as JSON in
/// `Application Support/IdeaMemo/store.json`; attachment files live next to it in `attachments/`.
@Observable
final class NoteStore {
    private(set) var notes: [Note] = []
    private(set) var pinnedTags: Set<String> = []
    var lastError: String?

    private let rootDir: URL
    private let notesURL: URL
    private let attachmentsDir: URL
    @ObservationIgnored private var file: StoreFile = StoreFile()
    @ObservationIgnored private var imageCache: [String: UIImage] = [:]
    @ObservationIgnored private var audioDurationCache: [String: Int64] = [:]

    init() {
        let fileManager = FileManager.default
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        rootDir = support.appendingPathComponent("IdeaMemo", isDirectory: true)
        notesURL = rootDir.appendingPathComponent("store.json")
        attachmentsDir = rootDir.appendingPathComponent("attachments", isDirectory: true)
        try? fileManager.createDirectory(at: attachmentsDir, withIntermediateDirectories: true)
        load()
        if !file.didSeed && notes.isEmpty {
            seedSampleNotes()
        }
    }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: notesURL) else { return }
        do {
            let decoded = try JSONDecoder().decode(StoreFile.self, from: data)
            file = decoded
            notes = decoded.notes
            pinnedTags = Set(decoded.pinnedTags)
        } catch {
            lastError = Lf("数据加载失败：%@", error.localizedDescription)
        }
    }

    private func persist() {
        file.notes = notes
        file.pinnedTags = Array(pinnedTags)
        do {
            let data = try JSONEncoder().encode(file)
            try data.write(to: notesURL, options: .atomic)
        } catch {
            lastError = Lf("保存失败：%@", error.localizedDescription)
        }
    }

    private func seedSampleNotes() {
        let now = Date.nowMillis
        let hour: Int64 = 3600 * 1000
        let day: Int64 = 24 * hour
        let samples: [(String?, String, Int64, Bool)] = [
            (
                "欢迎使用 IdeaMemo",
                "这是一款用 **SwiftUI** 重新实现的卡片笔记应用，核心功能与 Android 版保持一致。\n\n- 正文支持 Markdown 渲染\n- 输入 `#标签` 自动归类，支持多级标签如 `#灵感/产品`\n- 右上角 `+` 新建，点击卡片查看详情\n\n#欢迎 #IdeaMemo",
                now - 2 * hour,
                true
            ),
            (
                nil,
                "把想法记下来，比记住它更重要。\n\n试试左上角的「选择」批量移入回收站，或点右上角的骰子随机回顾一条旧笔记。",
                now - day,
                false
            ),
            (
                "Markdown 示例",
                "## 二级标题\n> 引用一段话\n\n1. 有序列表\n2. 支持 `行内代码` 与 **加粗**\n\n```\n代码块也可以渲染\n```\n\n#示例/格式",
                now - 3 * day,
                false
            )
        ]
        for sample in samples {
            let note = Note(
                id: file.nextId,
                title: sample.0,
                content: sample.1,
                tags: TagParser.tags(in: sample.1),
                createTime: sample.2,
                updateTime: sample.2,
                isPinned: sample.3
            )
            file.nextId += 1
            notes.append(note)
        }
        file.didSeed = true
        persist()
    }

    // MARK: - Queries

    var activeNotes: [Note] {
        notes.filter { !$0.isDeleted }
    }

    var trashedNotes: [Note] {
        notes.filter { $0.isDeleted }.sorted { $0.updateTime > $1.updateTime }
    }

    /// Pinned notes first, then most recently updated.
    var sortedActiveNotes: [Note] {
        activeNotes.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            return lhs.updateTime > rhs.updateTime
        }
    }

    /// Pinned notes first, then ordered by the user-selected `SortTime`
    /// (same as Android: stable sort by `isCollected`, then the SQL sort order).
    func sortedActiveNotes(by sort: SortTime) -> [Note] {
        let active = activeNotes
        let sorted: [Note]
        switch sort {
        case .updateTimeDesc:
            sorted = active.sorted { $0.updateTime > $1.updateTime }
        case .updateTimeAsc:
            sorted = active.sorted { $0.updateTime < $1.updateTime }
        case .createTimeDesc:
            sorted = active.sorted { $0.createTime > $1.createTime }
        case .createTimeAsc:
            sorted = active.sorted { $0.createTime < $1.createTime }
        }
        // Stable partition: pinned notes keep the chosen order among themselves.
        let pinned = sorted.filter { $0.isPinned }
        let others = sorted.filter { !$0.isPinned }
        return pinned + others
    }

    /// Active notes created on a given calendar day, newest first (mirrors Android `getNoteShowOnDate`).
    func notes(on day: Date) -> [Note] {
        let calendar = Calendar.current
        return activeNotes
            .filter { calendar.isDate(Date(millis: $0.createTime), inSameDayAs: day) }
            .sorted { $0.createTime > $1.createTime }
    }

    /// Number of active notes per calendar day (start of day). Android buckets by `updateTime`
    /// when the list is sorted by update time, otherwise by `createTime`.
    func dayCounts(useUpdateTime: Bool) -> [Date: Int] {
        let calendar = Calendar.current
        var counts: [Date: Int] = [:]
        for note in activeNotes {
            let millis = useUpdateTime ? note.updateTime : note.createTime
            let day = calendar.startOfDay(for: Date(millis: millis))
            counts[day, default: 0] += 1
        }
        return counts
    }

    /// First image attachment per calendar day, used as the calendar day thumbnail.
    func firstImageByDay(useUpdateTime: Bool) -> [Date: Attachment] {
        let calendar = Calendar.current
        let ordered = activeNotes.sorted { $0.createTime > $1.createTime }
        var result: [Date: Attachment] = [:]
        for note in ordered {
            let millis = useUpdateTime ? note.updateTime : note.createTime
            let day = calendar.startOfDay(for: Date(millis: millis))
            if result[day] != nil { continue }
            if let image = note.attachments.first(where: { $0.type == .image && !$0.fileName.isEmpty }) {
                result[day] = image
            }
        }
        return result
    }

    /// Tags ordered by most recent use (first appearance while scanning notes by `updateTime` desc).
    func recentTagOrder() -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        let ordered = activeNotes.sorted { $0.updateTime > $1.updateTime }
        for note in ordered {
            for tag in note.tags where seen.insert(tag).inserted {
                result.append(tag)
            }
        }
        return result
    }

    func note(id: Int64) -> Note? {
        notes.first { $0.id == id }
    }

    private func index(of id: Int64) -> Int? {
        notes.firstIndex { $0.id == id }
    }

    func notes(taggedWith tag: String) -> [Note] {
        sortedActiveNotes.filter { $0.tags.contains(tag) }
    }

    /// Distinct years (newest first) in which active notes were created.
    func years() -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        let ordered = activeNotes.sorted { $0.createTime > $1.createTime }
        for note in ordered {
            let year = DateText.year(note.createTime)
            if seen.insert(year).inserted {
                result.append(year)
            }
        }
        return result
    }

    /// Active notes created within a given `yyyy` year, newest first.
    func notes(inYear year: String) -> [Note] {
        activeNotes
            .filter { DateText.year($0.createTime) == year }
            .sorted { $0.createTime > $1.createTime }
    }

    /// Active notes whose `createTime` lies in `[start, end]`, newest first
    /// (mirrors Android `getNotesByCreateTimeRange`).
    func notes(from start: Int64, to end: Int64) -> [Note] {
        activeNotes
            .filter { $0.createTime >= start && $0.createTime <= end }
            .sorted { $0.createTime > $1.createTime }
    }

    func matches(_ note: Note, query: String) -> Bool {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return true }
        if note.content.localizedCaseInsensitiveContains(keyword) { return true }
        if let title = note.title, title.localizedCaseInsensitiveContains(keyword) { return true }
        return note.tags.contains { $0.localizedCaseInsensitiveContains(keyword) }
    }

    func search(_ query: String) -> [Note] {
        sortedActiveNotes.filter { matches($0, query: query) }
    }

    // MARK: - Note mutations

    private func normalizedTitle(_ title: String?) -> String? {
        guard let title else { return nil }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    @discardableResult
    func addNote(
        title: String?,
        content: String,
        attachments: [Attachment] = [],
        createTime: Int64? = nil
    ) -> Note {
        let now = Date.nowMillis
        let created = createTime ?? now
        let note = Note(
            id: file.nextId,
            title: normalizedTitle(title),
            content: content,
            tags: TagParser.tags(in: content),
            createTime: created,
            updateTime: now,
            attachments: attachments
        )
        file.nextId += 1
        notes.insert(note, at: 0)
        persist()
        return note
    }

    func updateNote(id: Int64, title: String?, content: String, attachments: [Attachment]) {
        guard let i = index(of: id) else { return }
        notes[i].title = normalizedTitle(title)
        notes[i].content = content
        notes[i].tags = TagParser.tags(in: content)
        notes[i].attachments = attachments
        notes[i].updateTime = Date.nowMillis
        persist()
    }

    func togglePin(_ id: Int64) {
        guard let i = index(of: id) else { return }
        notes[i].isPinned.toggle()
        persist()
    }

    func moveToTrash(_ ids: [Int64]) {
        let target = Set(ids)
        for i in notes.indices where target.contains(notes[i].id) {
            notes[i].isDeleted = true
        }
        persist()
    }

    func restore(_ ids: [Int64]) {
        let target = Set(ids)
        for i in notes.indices where target.contains(notes[i].id) {
            notes[i].isDeleted = false
            notes[i].updateTime = Date.nowMillis
        }
        persist()
    }

    func deletePermanently(_ ids: [Int64]) {
        let target = Set(ids)
        let removed = notes.filter { target.contains($0.id) }
        for note in removed {
            for attachment in note.attachments {
                try? FileManager.default.removeItem(at: attachmentURL(attachment))
                imageCache.removeValue(forKey: attachment.fileName)
            }
        }
        notes.removeAll { target.contains($0.id) }
        persist()
    }

    func emptyTrash() {
        deletePermanently(trashedNotes.map(\.id))
    }

    // MARK: - Comments

    func addComment(noteId: Int64, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = index(of: noteId) else { return }
        let comment = NoteComment(id: file.nextCommentId, text: trimmed, createTime: Date.nowMillis)
        file.nextCommentId += 1
        notes[i].comments.append(comment)
        persist()
    }

    func deleteComment(noteId: Int64, commentId: Int64) {
        guard let i = index(of: noteId) else { return }
        notes[i].comments.removeAll { $0.id == commentId }
        persist()
    }

    // MARK: - Tags

    func allTags() -> [TagSummary] {
        var counts: [String: Int] = [:]
        for note in activeNotes {
            for tag in note.tags {
                counts[tag, default: 0] += 1
            }
        }
        return counts.map { TagSummary(tag: $0.key, count: $0.value, isPinned: pinnedTags.contains($0.key)) }
            .sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.tag.localizedCompare(rhs.tag) == .orderedAscending
            }
    }

    func toggleTagPin(_ tag: String) {
        if pinnedTags.contains(tag) {
            pinnedTags.remove(tag)
        } else {
            pinnedTags.insert(tag)
        }
        persist()
    }

    /// Renames a tag (including its children) across every note's content, tag list and pinned tags.
    func renameTag(from old: String, to new: String) {
        let oldBase = TagParser.plain(old).trimmingCharacters(in: .whitespaces)
        let newBase = TagParser.plain(new).trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
        guard !oldBase.isEmpty, !newBase.isEmpty, oldBase != newBase else { return }
        let newFull = "#" + newBase

        for i in notes.indices {
            let updated = TagParser.replacingTag(in: notes[i].content, old: oldBase, new: newBase)
            if updated != notes[i].content {
                notes[i].content = updated
            }
            notes[i].tags = dedupe(notes[i].tags.map { (tag: String) -> String in
                let stripped = TagParser.plain(tag)
                if stripped == oldBase { return newFull }
                if stripped.hasPrefix(oldBase + "/") {
                    return newFull + String(stripped.dropFirst(oldBase.count))
                }
                return tag
            })
        }

        pinnedTags = Set(pinnedTags.map { (tag: String) -> String in
            let stripped = TagParser.plain(tag)
            if stripped == oldBase { return newFull }
            if stripped.hasPrefix(oldBase + "/") {
                return newFull + String(stripped.dropFirst(oldBase.count))
            }
            return tag
        })
        persist()
    }

    /// Removes a tag (and its children) from all notes; the notes themselves are kept.
    func deleteTag(_ tag: String) {
        let base = TagParser.plain(tag).trimmingCharacters(in: .whitespaces)
        guard !base.isEmpty else { return }
        for i in notes.indices {
            let updated = TagParser.removingTag(in: notes[i].content, tag: base)
            if updated != notes[i].content {
                notes[i].content = updated
            }
            notes[i].tags = TagParser.tags(in: notes[i].content)
        }
        pinnedTags = Set(pinnedTags.filter { (tag: String) -> Bool in
            let stripped = TagParser.plain(tag)
            return !(stripped == base || stripped.hasPrefix(base + "/"))
        })
        persist()
    }

    private func dedupe(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }

    // MARK: - Attachments

    func attachmentURL(_ attachment: Attachment) -> URL {
        attachmentsDir.appendingPathComponent(attachment.fileName)
    }

    func saveAttachmentData(_ data: Data, type: Attachment.Kind = .image, ext: String = "jpg") -> Attachment? {
        let fileName = "att_\(UUID().uuidString).\(ext)"
        let url = attachmentsDir.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: .atomic)
            return Attachment(type: type, fileName: fileName)
        } catch {
            lastError = Lf("附件保存失败：%@", error.localizedDescription)
            return nil
        }
    }

    func image(for attachment: Attachment) -> UIImage? {
        guard attachment.type == .image, !attachment.fileName.isEmpty else { return nil }
        if let cached = imageCache[attachment.fileName] {
            return cached
        }
        guard let image = UIImage(contentsOfFile: attachmentURL(attachment).path) else { return nil }
        imageCache[attachment.fileName] = image
        return image
    }

    /// Duration in milliseconds of an audio attachment (cached, `0` when the file is missing).
    func audioDuration(for attachment: Attachment) -> Int64 {
        guard attachment.type == .audio, !attachment.fileName.isEmpty else { return 0 }
        if let cached = audioDurationCache[attachment.fileName] {
            return cached
        }
        let url = attachmentURL(attachment)
        guard FileManager.default.fileExists(atPath: url.path) else { return 0 }
        let player = try? AVAudioPlayer(contentsOf: url)
        let ms = Int64((player?.duration ?? 0) * 1000)
        audioDurationCache[attachment.fileName] = ms
        return ms
    }

    // MARK: - Backup / import / export

    func exportBackupData() -> Data? {
        let backup = BackupFile(exportedAt: Date.nowMillis, pinnedTags: Array(pinnedTags), notes: notes)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(backup)
    }

    /// Imports a JSON backup produced by `exportBackupData()`. Existing notes are kept;
    /// notes with a conflicting id are assigned a new one.
    func importBackup(data: Data) -> Int {
        do {
            let backup = try JSONDecoder().decode(BackupFile.self, from: data)
            var existingIds = Set(notes.map(\.id))
            var maxId = file.nextId
            var maxCommentId = file.nextCommentId
            var imported = 0
            for var note in backup.notes {
                if existingIds.contains(note.id) {
                    note.id = maxId
                }
                if note.id >= maxId { maxId = note.id + 1 }
                for comment in note.comments where comment.id >= maxCommentId {
                    maxCommentId = comment.id + 1
                }
                notes.append(note)
                existingIds.insert(note.id)
                imported += 1
            }
            file.nextId = maxId
            file.nextCommentId = maxCommentId
            pinnedTags.formUnion(backup.pinnedTags)
            persist()
            return imported
        } catch {
            lastError = Lf("备份文件解析失败：%@", error.localizedDescription)
            return 0
        }
    }

    /// Imports Markdown / TXT using the same parsing rules as the Android app.
    func importPlainText(_ text: String, fileName: String) -> Int {
        let items = ImportParser.parse(text: text, fileName: fileName)
        guard !items.isEmpty else { return 0 }
        var count = 0
        for item in items {
            let note = Note(
                id: file.nextId,
                title: item.title,
                content: item.content,
                tags: item.tags,
                createTime: item.createTime,
                updateTime: item.createTime
            )
            file.nextId += 1
            notes.append(note)
            count += 1
        }
        persist()
        return count
    }

    /// Produces a Markdown file in the exact format the Android app exports
    /// (`### yyyy/MM/dd HH:mm` + optional `<!-- title: ... -->`), so both apps can re-import each other.
    func exportMarkdown() -> String {
        var output = ""
        let ordered = activeNotes.sorted { $0.createTime < $1.createTime }
        for note in ordered {
            output += exportMarkdown(for: note)
        }
        return output
    }

    /// Single-note Markdown export using the same format as `exportMarkdown()`.
    func exportMarkdown(for note: Note) -> String {
        var output = "### \(DateText.markdown(note.createTime))\n"
        if let title = note.title, !title.isEmpty {
            let singleLine = title.replacingOccurrences(of: "\n", with: " ")
            output += "<!-- title: \(singleLine) -->\n"
        }
        output += note.content
        output += "\n\n"
        return output
    }

    // MARK: - Full archive backup (HTML-ZIP / TXT-ZIP)

    func attachmentData(_ attachment: Attachment) -> Data? {
        guard !attachment.fileName.isEmpty else { return nil }
        return try? Data(contentsOf: attachmentURL(attachment))
    }

    /// Android-compatible full backup: `IdeaMemo.html` plus
    /// `file/yyyy-MM-dd/<noteId>/<file>` entries for images and audio.
    func exportHTMLZip() -> Data? {
        let ordered = activeNotes.sorted { $0.createTime > $1.createTime }
        let html = HTMLBackup.html(notes: ordered)
        var writer = ZipArchive.Writer()
        writer.add(path: "IdeaMemo.html", data: Data(html.utf8))
        for note in ordered {
            for attachment in note.attachments where attachment.type == .image || attachment.type == .audio {
                guard let data = attachmentData(attachment) else { continue }
                let path = HTMLBackup.attachmentPath(note: note, attachment: attachment)
                writer.add(path: path, data: data, compress: false)
            }
        }
        return writer.finalize()
    }

    /// TXT export tree (one `.txt` per note plus image/audio files), packaged as a ZIP.
    func exportTXTZip() -> Data? {
        let ordered = activeNotes.sorted { $0.createTime > $1.createTime }
        var writer = ZipArchive.Writer()
        var usedNames: [String: Int] = [:]
        for note in ordered {
            var base = HTMLBackup.txtFileBaseName(for: note)
            let key = base.lowercased()
            if let seen = usedNames[key] {
                usedNames[key] = seen + 1
                base = "\(base)_\(seen)"
            } else {
                usedNames[key] = 1
            }
            let path = "IdeaMemo/\(base)_\(note.createTime).txt"
            writer.add(path: path, data: Data(HTMLBackup.txtContent(for: note).utf8))
            for attachment in note.attachments where attachment.type == .image || attachment.type == .audio {
                guard let data = attachmentData(attachment) else { continue }
                let mediaPath = "IdeaMemo/" + HTMLBackup.attachmentPath(note: note, attachment: attachment)
                writer.add(path: mediaPath, data: data, compress: false)
            }
        }
        return writer.finalize()
    }

    /// Imports a ZIP produced by `exportHTMLZip()` / `exportTXTZip()` or the Android app.
    /// Detects an HTML backup first, then falls back to per-file TXT / Markdown entries.
    func importZipBackup(_ data: Data) -> Int {
        let entries: [String: Data]
        do {
            entries = try ZipArchive.extract(data)
        } catch {
            lastError = Lf("ZIP 解析失败：%@", error.localizedDescription)
            return 0
        }

        if let htmlKey = entries.keys
            .filter({ let lower = $0.lowercased(); return lower.hasSuffix(".html") || lower.hasSuffix(".htm") })
            .sorted()
            .first,
           let htmlData = entries[htmlKey] {
            let html = String(data: htmlData, encoding: .utf8) ?? String(decoding: htmlData, as: UTF8.self)
            let baseDir = (htmlKey as NSString).deletingLastPathComponent
            let count = importHTML(html: html) { src in
                let normalized = HTMLBackup.normalizeRelativePath(src, relativeTo: baseDir)
                return entries[normalized]
            }
            if count == 0 { lastError = "HTML 备份中没有可导入的笔记" }
            return count
        }

        let textKeys = entries.keys
            .filter { key in
                let lower = key.lowercased()
                return lower.hasSuffix(".txt") || lower.hasSuffix(".md") || lower.hasSuffix(".markdown")
            }
            .sorted()
        guard !textKeys.isEmpty else {
            lastError = "ZIP 中没有找到 HTML 或 TXT 笔记文件"
            return 0
        }
        var total = 0
        for key in textKeys {
            guard let textData = entries[key] else { continue }
            let text = String(data: textData, encoding: .utf8) ?? String(decoding: textData, as: UTF8.self)
            total += importPlainText(text, fileName: (key as NSString).lastPathComponent)
        }
        if total == 0 { lastError = "没有解析到笔记内容" }
        return total
    }

    /// Imports a standalone `.html` backup. `loadFile` resolves an `img` / `audio` `src`
    /// relative to the HTML file and returns its bytes (or `nil` when missing).
    func importHTMLBackupText(_ html: String, loadFile: (String) -> Data?) -> Int {
        let count = importHTML(html: html, loadFile: loadFile)
        if count == 0 { lastError = "HTML 中没有可导入的笔记" }
        return count
    }

    private func importHTML(html: String, loadFile: (String) -> Data?) -> Int {
        let parsed = HTMLBackup.parse(html: html)
        guard !parsed.isEmpty else { return 0 }
        var count = 0
        for item in parsed {
            var attachments: [Attachment] = []
            for itemFile in item.files {
                guard let bytes = loadFile(itemFile.src), !bytes.isEmpty else { continue }
                let fallbackExt = itemFile.kind == .image ? "jpg" : "m4a"
                let ext = HTMLBackup.fileExtension(itemFile.src, fallback: fallbackExt)
                if let saved = saveAttachmentData(bytes, type: itemFile.kind, ext: ext) {
                    var attachment = saved
                    if itemFile.kind == .audio {
                        let original = (itemFile.src as NSString).lastPathComponent
                        attachment.description = original.isEmpty ? attachment.fileName : original
                    }
                    attachments.append(attachment)
                }
            }
            var tags = TagParser.tags(in: item.content)
            for tag in item.tags where !tags.contains(tag) {
                tags.append(tag)
            }
            let note = Note(
                id: file.nextId,
                title: item.title,
                content: item.content,
                tags: tags,
                createTime: item.createTime,
                updateTime: item.createTime,
                attachments: attachments
            )
            file.nextId += 1
            notes.insert(note, at: 0)
            count += 1
        }
        if count > 0 {
            persist()
        }
        return count
    }
}
