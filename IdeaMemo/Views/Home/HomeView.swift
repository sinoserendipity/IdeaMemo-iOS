import SwiftUI

enum HomeRoute: Hashable {
    case note(Int64)
    case tag(String)
}

struct EditorTarget: Identifiable {
    /// Note id, or 0 when creating a new note.
    let id: Int64
    let isNew: Bool
}

struct HomeView: View {
    @Environment(NoteStore.self) private var store
    @Environment(AppSettings.self) private var settings

    @State private var path: [HomeRoute] = []
    @State private var query = ""
    @State private var selectedTag: String?
    @State private var isSelecting = false
    @State private var selection = Set<Int64>()
    @State private var editorTarget: EditorTarget?

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredNotes: [Note] {
        var list = store.sortedActiveNotes
        if let tag = selectedTag {
            list = list.filter { $0.tags.contains(tag) }
        }
        if !trimmedQuery.isEmpty {
            list = list.filter { store.matches($0, query: trimmedQuery) }
        }
        return list
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                searchBar
                if !isSelecting && trimmedQuery.isEmpty {
                    tagBar
                }
                noteList
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("IdeaMemo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .note(let id):
                    NoteDetailView(noteId: id)
                case .tag(let tag):
                    TagNotesView(tag: tag)
                }
            }
            .sheet(item: $editorTarget) { target in
                NoteEditorView(existing: target.isNew ? nil : store.note(id: target.id))
            }
            .safeAreaInset(edge: .bottom) {
                if isSelecting {
                    selectionBar
                }
            }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button(isSelecting ? "完成" : "选择") {
                isSelecting.toggle()
                if !isSelecting {
                    selection.removeAll()
                }
            }
            .disabled(store.activeNotes.isEmpty && !isSelecting)
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button {
                randomWalk()
            } label: {
                Image(systemName: "shuffle")
            }
            Button {
                editorTarget = EditorTarget(id: 0, isNew: true)
            } label: {
                Image(systemName: "plus")
            }
        }
    }

    // MARK: - Search

    private var searchBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("搜索标题、正文或标签", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit {
                        settings.recordSearch(query)
                    }
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            if trimmedQuery.isEmpty && !settings.searchHistory.isEmpty {
                searchHistoryRow
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private var searchHistoryRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Text("最近搜索")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(settings.searchHistory, id: \.self) { item in
                    Button {
                        query = item
                    } label: {
                        Text(item)
                            .font(.caption)
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Theme.accentSoft)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Button("清空") {
                    settings.clearSearchHistory()
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 2)
        }
    }

    // MARK: - Tag filter row

    private var tagBar: some View {
        let tags = store.allTags()
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    selectedTag = nil
                } label: {
                    TagChip(text: "全部", isSelected: selectedTag == nil)
                }
                .buttonStyle(.plain)

                ForEach(tags.prefix(20)) { item in
                    Button {
                        selectedTag = (selectedTag == item.tag) ? nil : item.tag
                    } label: {
                        TagChip(text: TagParser.display(item.tag), isSelected: selectedTag == item.tag)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }

    // MARK: - List

    @ViewBuilder
    private var noteList: some View {
        let list = filteredNotes
        if list.isEmpty {
            if trimmedQuery.isEmpty {
                EmptyStateView(
                    icon: "note.text",
                    title: selectedTag == nil ? "还没有笔记" : "该标签下暂无笔记",
                    message: "点右上角 + 记下第一条灵感"
                )
            } else {
                EmptyStateView(icon: "magnifyingglass", title: "没有找到相关笔记", message: "换个关键词试试")
            }
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(list) { note in
                        NoteCardView(
                            note: note,
                            isSelecting: isSelecting,
                            isSelected: selection.contains(note.id)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            handleTap(note)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
        }
    }

    private var selectionBar: some View {
        HStack {
            Text("已选 \(selection.count) 条")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Button(role: .destructive) {
                store.moveToTrash(Array(selection))
                selection.removeAll()
                isSelecting = false
            } label: {
                Label("移入回收站", systemImage: "trash")
            }
            .disabled(selection.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    // MARK: - Actions

    private func handleTap(_ note: Note) {
        if isSelecting {
            if selection.contains(note.id) {
                selection.remove(note.id)
            } else {
                selection.insert(note.id)
            }
        } else {
            path.append(.note(note.id))
        }
    }

    private func randomWalk() {
        guard let note = store.activeNotes.randomElement() else { return }
        path.append(.note(note.id))
    }
}
