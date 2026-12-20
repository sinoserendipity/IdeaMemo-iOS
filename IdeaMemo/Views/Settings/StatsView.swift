import SwiftUI

struct StatsView: View {
    @Environment(NoteStore.self) private var store

    private var activeNotes: [Note] {
        store.activeNotes
    }

    private var totalWords: Int {
        activeNotes.reduce(0) { $0 + $1.content.count }
    }

    private var recordedDays: Int {
        Set(activeNotes.map { DateText.day($0.createTime) }).count
    }

    private var imageCount: Int {
        activeNotes.reduce(0) { $0 + $1.attachments.filter { $0.type == .image }.count }
    }

    private var commentCount: Int {
        activeNotes.reduce(0) { $0 + $1.comments.count }
    }

    private var tagCount: Int {
        store.allTags().count
    }

    private var pinnedCount: Int {
        activeNotes.filter { $0.isPinned }.count
    }

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HeatMapView()
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                LazyVGrid(columns: columns, spacing: 12) {
                    statCard(icon: "note.text", title: "笔记总数", value: "\(activeNotes.count)")
                    statCard(icon: "calendar", title: "记录天数", value: "\(recordedDays)")
                    statCard(icon: "character.cursor.ibeam", title: "总字数", value: "\(totalWords)")
                    statCard(icon: "photo", title: "图片数", value: "\(imageCount)")
                    statCard(icon: "number", title: "标签数", value: "\(tagCount)")
                    statCard(icon: "bubble.right", title: "评论数", value: "\(commentCount)")
                    statCard(icon: "pin", title: "置顶笔记", value: "\(pinnedCount)")
                    statCard(icon: "trash", title: "回收站", value: "\(store.trashedNotes.count)")
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("统计")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func statCard(icon: String, title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .foregroundStyle(Theme.accent)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.title2.weight(.bold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
