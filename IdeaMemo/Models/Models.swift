import Foundation

// MARK: - Timestamp helpers

extension Date {
    /// Current time in epoch milliseconds (the Android app stores all times as `Long` millis).
    static var nowMillis: Int64 {
        Int64((Date().timeIntervalSince1970 * 1000).rounded())
    }

    init(millis: Int64) {
        self.init(timeIntervalSince1970: Double(millis) / 1000)
    }
}

// MARK: - Attachment

/// A file attached to a note. On iOS the file lives in `Application Support/IdeaMemo/attachments/`
/// and `fileName` is relative to that directory (the Android version stores an absolute path).
struct Attachment: Codable, Hashable, Identifiable {
    enum Kind: String, Codable, CaseIterable {
        case audio, image, video, generic, file
    }

    var id: String = UUID().uuidString
    var type: Kind = .image
    var fileName: String = ""
    var description: String = ""

    init(type: Kind = .image, fileName: String = "", description: String = "") {
        self.type = type
        self.fileName = fileName
        self.description = description
    }
}

// MARK: - Comment

struct NoteComment: Codable, Hashable, Identifiable {
    var id: Int64
    var text: String
    var createTime: Int64

    init(id: Int64, text: String, createTime: Int64 = Date.nowMillis) {
        self.id = id
        self.text = text
        self.createTime = createTime
    }
}

// MARK: - Note

struct Note: Codable, Hashable, Identifiable {
    var id: Int64
    var title: String?
    var content: String
    /// Tags derived from `content` (or supplied explicitly by an import). Values keep the leading `#`.
    var tags: [String]
    var createTime: Int64
    var updateTime: Int64
    var isPinned: Bool
    var isDeleted: Bool
    var attachments: [Attachment]
    var comments: [NoteComment]

    init(
        id: Int64 = 0,
        title: String? = nil,
        content: String = "",
        tags: [String] = [],
        createTime: Int64 = Date.nowMillis,
        updateTime: Int64? = nil,
        isPinned: Bool = false,
        isDeleted: Bool = false,
        attachments: [Attachment] = [],
        comments: [NoteComment] = []
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.tags = tags
        self.createTime = createTime
        self.updateTime = updateTime ?? createTime
        self.isPinned = isPinned
        self.isDeleted = isDeleted
        self.attachments = attachments
        self.comments = comments
    }
}

// MARK: - Tag summary (computed on the fly)

struct TagSummary: Identifiable, Hashable {
    var tag: String
    var count: Int
    var isPinned: Bool

    var id: String { tag }
}

// MARK: - Persistence containers

/// On-disk format of `store.json`.
struct StoreFile: Codable {
    var version: Int = 1
    var nextId: Int64 = 1
    var nextCommentId: Int64 = 1
    var pinnedTags: [String] = []
    var notes: [Note] = []
    var didSeed: Bool = false
}

/// Portable backup format (`.json` exported from Settings).
struct BackupFile: Codable {
    var app: String = "IdeaMemo-iOS"
    var version: Int = 1
    var exportedAt: Int64 = Date.nowMillis
    var pinnedTags: [String] = []
    var notes: [Note] = []
}
