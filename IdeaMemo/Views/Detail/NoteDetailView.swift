import SwiftUI

struct NoteDetailView: View {
    @Environment(NoteStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    let noteId: Int64

    @State private var showEditor = false
    @State private var commentText = ""
    @State private var showDeleteConfirm = false
    @State private var shareItem: ShareImageItem?
    @State private var selectedTag: String?

    private var note: Note? {
        store.note(id: noteId)
    }

    private var canSendComment: Bool {
        !commentText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        Group {
            if let note = note {
                content(note)
            } else {
                EmptyStateView(icon: "trash", title: "笔记不存在", message: "它可能已被彻底删除")
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("笔记详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .sheet(isPresented: $showEditor) {
            NoteEditorView(existing: note)
        }
        .sheet(item: $shareItem) { item in
            ActivityView(items: [item.image])
        }
        .navigationDestination(item: $selectedTag) { tag in
            TagNotesView(tag: tag)
        }
        .onDisappear {
            AudioPlayback.shared.stop()
        }
        .confirmationDialog("移入回收站？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("移入回收站", role: .destructive) {
                store.moveToTrash([noteId])
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("之后可在「设置 → 回收站」中恢复")
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if let note = note {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let text = shareText(note) {
                    ShareLink(item: text) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                Menu {
                    Button {
                        shareAsImage(note)
                    } label: {
                        Label("分享为图片", systemImage: "photo.on.rectangle")
                    }
                    Button {
                        store.togglePin(noteId)
                    } label: {
                        Label(LocalizedStringKey(note.isPinned ? "取消置顶" : "置顶"), systemImage: note.isPinned ? "pin.slash" : "pin")
                    }
                    Button {
                        showEditor = true
                    } label: {
                        Label("编辑", systemImage: "pencil")
                    }
                    Divider()
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("移入回收站", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
    }

    // MARK: - Content

    private func content(_ note: Note) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let title = note.title, !title.isEmpty {
                    Text(title)
                        .font(.title2.weight(.bold))
                }

                HStack(spacing: 6) {
                    Text(DateText.full(note.createTime))
                    if note.updateTime > note.createTime + 1000 {
                        Text("· 编辑于 \(DateText.full(note.updateTime))")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if !note.content.isEmpty {
                    MarkdownView(text: note.content) { tag in
                        selectedTag = tag
                    }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }

                let images = note.attachments
                    .filter { $0.type == .image }
                    .compactMap { store.image(for: $0) }
                if !images.isEmpty {
                    NoteImagePager(images: images, dateText: DateText.full(note.createTime))
                }

                let audios = note.attachments.filter { $0.type == .audio }
                if !audios.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(audios) { attachment in
                            AudioPlayerCard(attachment: attachment)
                        }
                    }
                }

                if !note.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(note.tags, id: \.self) { tag in
                                Button {
                                    selectedTag = tag
                                } label: {
                                    TagChip(text: TagParser.display(tag))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                commentsSection(note)
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom) {
            commentInput(note)
        }
    }

    @ViewBuilder
    private func commentsSection(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("评论 \(note.comments.count)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.top, 6)

            if note.comments.isEmpty {
                Text("还没有评论，在下方说点什么吧")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            } else {
                ForEach(note.comments) { comment in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(comment.text)
                            .font(.subheadline)
                        Text(DateText.full(comment.createTime))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contextMenu {
                        Button(role: .destructive) {
                            store.deleteComment(noteId: note.id, commentId: comment.id)
                        } label: {
                            Label("删除评论", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }

    private func commentInput(_ note: Note) -> some View {
        HStack(spacing: 8) {
            TextField("写评论…", text: $commentText, axis: .vertical)
                .lineLimit(1...3)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Button {
                store.addComment(noteId: note.id, text: commentText)
                commentText = ""
            } label: {
                Image(systemName: "paperplane.fill")
                    .foregroundStyle(canSendComment ? Theme.accent : Color.secondary)
            }
            .disabled(!canSendComment)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    private func shareAsImage(_ note: Note) {
        let images = note.attachments
            .filter { $0.type == .image }
            .compactMap { store.image(for: $0) }
        if let image = ShareImageRenderer.render(note: note, images: images, autoLink: settings.autoLinkEnabled) {
            shareItem = ShareImageItem(image: image)
        }
    }

    private func shareText(_ note: Note) -> String? {
        var parts: [String] = []
        if let title = note.title, !title.isEmpty {
            parts.append(title)
        }
        if !note.content.isEmpty {
            parts.append(note.content)
        }
        return parts.isEmpty ? nil : parts.joined(separator: "\n\n")
    }
}
