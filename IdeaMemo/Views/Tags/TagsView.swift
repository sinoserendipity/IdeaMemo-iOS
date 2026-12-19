import SwiftUI

struct TagsView: View {
    @Environment(NoteStore.self) private var store

    @State private var path: [String] = []
    @State private var renameTarget: String?
    @State private var renameText: String = ""
    @State private var deleteTarget: String?

    private var tags: [TagSummary] {
        store.allTags()
    }

    private var renameBinding: Binding<Bool> {
        Binding(
            get: { renameTarget != nil },
            set: { newValue in
                if !newValue { renameTarget = nil }
            }
        )
    }

    private var deleteBinding: Binding<Bool> {
        Binding(
            get: { deleteTarget != nil },
            set: { newValue in
                if !newValue { deleteTarget = nil }
            }
        )
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if tags.isEmpty {
                    EmptyStateView(icon: "number", title: "还没有标签", message: "在笔记正文里输入 #标签 即可自动归类")
                } else {
                    List {
                        Section {
                            ForEach(tags) { item in
                                Button {
                                    path.append(item.tag)
                                } label: {
                                    tagRow(item)
                                }
                                .buttonStyle(.plain)
                                .listRowBackground(Theme.card)
                                .contextMenu {
                                    Button {
                                        store.toggleTagPin(item.tag)
                                    } label: {
                                        Label(
                                            item.isPinned ? "取消置顶" : "置顶",
                                            systemImage: item.isPinned ? "pin.slash" : "pin"
                                        )
                                    }
                                    Button {
                                        renameText = TagParser.plain(item.tag)
                                        renameTarget = item.tag
                                    } label: {
                                        Label("重命名", systemImage: "pencil")
                                    }
                                    Button(role: .destructive) {
                                        deleteTarget = item.tag
                                    } label: {
                                        Label("删除标签", systemImage: "trash")
                                    }
                                }
                            }
                        } header: {
                            Text("共 \(tags.count) 个标签 · 长按可置顶 / 重命名 / 删除")
                        }
                    }
                    .scrollContentBackground(.hidden)
                    .background(Theme.background)
                }
            }
            .navigationTitle("标签")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { tag in
                TagNotesView(tag: tag)
            }
            .alert("重命名标签", isPresented: renameBinding) {
                TextField("新标签名", text: $renameText)
                Button("取消", role: .cancel) {
                    renameTarget = nil
                }
                Button("确定") {
                    if let old = renameTarget {
                        store.renameTag(from: old, to: renameText)
                    }
                    renameTarget = nil
                }
            } message: {
                Text("所有笔记正文中的该标签（含子标签）会同步更新")
            }
            .confirmationDialog("删除标签？", isPresented: deleteBinding, titleVisibility: .visible) {
                Button("删除标签", role: .destructive) {
                    if let target = deleteTarget {
                        store.deleteTag(target)
                    }
                    deleteTarget = nil
                }
                Button("取消", role: .cancel) {
                    deleteTarget = nil
                }
            } message: {
                Text("只会从笔记正文中移除该标签，笔记本身会保留")
            }
        }
    }

    private func tagRow(_ item: TagSummary) -> some View {
        HStack(spacing: 10) {
            if item.isPinned {
                Image(systemName: "pin.fill")
                    .font(.caption)
                    .foregroundStyle(Theme.accent)
            }
            Text(TagParser.display(item.tag))
                .font(.body.weight(.medium))
                .foregroundStyle(Theme.accent)
            Spacer()
            Text("\(item.count)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Theme.field)
                .clipShape(Capsule())
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
