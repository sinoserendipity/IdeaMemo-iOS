import SwiftUI

struct TrashView: View {
    @Environment(NoteStore.self) private var store
    @State private var showEmptyConfirm = false

    private var notes: [Note] {
        store.trashedNotes
    }

    var body: some View {
        Group {
            if notes.isEmpty {
                EmptyStateView(icon: "trash", title: "回收站是空的", message: "删除的笔记会先进入这里，可随时恢复")
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(notes) { note in
                            trashCard(note)
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("回收站")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !notes.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("清空", role: .destructive) {
                        showEmptyConfirm = true
                    }
                }
            }
        }
        .confirmationDialog("清空回收站？", isPresented: $showEmptyConfirm, titleVisibility: .visible) {
            Button("彻底删除全部", role: .destructive) {
                store.emptyTrash()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("此操作不可恢复，笔记及其评论、图片都会被永久删除")
        }
    }

    private func trashCard(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title = note.title, !title.isEmpty {
                Text(title)
                    .font(.headline)
            }
            if !note.content.isEmpty {
                Text(note.content)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            HStack(spacing: 12) {
                Text(DateText.full(note.createTime))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("恢复") {
                    store.restore([note.id])
                }
                .font(.subheadline.weight(.medium))
                Button("彻底删除", role: .destructive) {
                    store.deletePermanently([note.id])
                }
                .font(.subheadline)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
