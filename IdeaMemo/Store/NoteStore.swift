import Foundation
import Observation
import UIKit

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
            lastError = "数据加载失败：\(error.localizedDescription)"
        }
    }

    private func persist() {
        file.notes = notes
        file.pinnedTags = Array(pinnedTags)
        do {
            let data = try JSONEncoder().encode(file)
            try data.write(to: notesURL, options: .atomic)
        } catch {
            lastError = "保存失败：\(error.localizedDescription)"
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

    func note(id: Int64) -> Note? {
        notes.first { $0.id == id }
    }

    private func index(of id: Int64) -> Int? {
        notes.firstIndex { $0.id == id }
    }

    func notes(taggedWith tag: String) -> [Note] {
        sortedActiveNotes.filter { $0.tags.contains(tag) }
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
            lastError = "附件保存失败：\(error.localizedDescription)"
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
            lastError = "备份文件解析失败：\(error.localizedDescription)"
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
            output += "### \(DateText.markdown(note.createTime))\n"
            if let title = note.title, !title.isEmpty {
                let singleLine = title.replacingOccurrences(of: "\n", with: " ")
                output += "<!-- title: \(singleLine) -->\n"
            }
            output += note.content
            output += "\n\n"
        }
        return output
    }
}
