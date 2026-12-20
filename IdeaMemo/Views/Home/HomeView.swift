import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum HomeRoute: Hashable {
    case note(Int64)
    case tag(String)
    case year(String)
    case dateRange(start: Int64, end: Int64)
    case randomWalk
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
    @State private var commentTarget: Note?
    @State private var commentDraft = ""
    @State private var deleteTarget: Note?
    @State private var shareItem: ShareImageItem?
    @State private var exportFile: ExportFile?
    @State private var exportName = "IdeaMemo-note"
    @State private var showExporter = false
    @State private var showDateRangePicker = false
    @State private var toastText: String?

    private var markdownType: UTType {
        UTType(filenameExtension: "md") ?? .plainText
    }

    private var commentBinding: Binding<Bool> {
        Binding(
            get: { commentTarget != nil },
            set: { newValue in
                if !newValue { commentTarget = nil }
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

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredNotes: [Note] {
        var list = store.sortedActiveNotes(by: settings.sortTime)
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
                case .year(let year):
                    YearDetailView(year: year)
                case .dateRange(let start, let end):
                    DateRangeView(start: start, end: end)
                case .randomWalk:
                    RandomWalkView()
                }
            }
            .sheet(item: $editorTarget) { target in
                NoteEditorView(existing: target.isNew ? nil : store.note(id: target.id))
            }
            .sheet(isPresented: $showDateRangePicker) {
                DateRangePickerSheet { start, end in
                    path.append(.dateRange(start: start, end: end))
                }
            }
            .safeAreaInset(edge: .bottom) {
                if isSelecting {
                    selectionBar
                } else {
                    QuickInputBar {
                        showToast("已保存")
                    }
                }
            }
            .overlay(alignment: .bottom) {
                toastOverlay
            }
            .animation(.easeInOut(duration: 0.2), value: toastText)
            .sheet(item: $shareItem) { item in
                ActivityView(items: [item.image])
            }
            .fileExporter(
                isPresented: $showExporter,
                document: exportFile,
                contentType: markdownType,
                defaultFilename: exportName
            ) { result in
                switch result {
                case .success:
                    showToast("已导出")
                case .failure(let error):
                    showToast(Lf("导出失败：%@", error.localizedDescription))
                }
            }
            .alert("批注", isPresented: commentBinding) {
                TextField("写评论…", text: $commentDraft)
                Button("取消", role: .cancel) {
                    commentDraft = ""
                    commentTarget = nil
                }
                Button("发送") {
                    sendComment()
                }
            } message: {
                Text(commentPrompt)
            }
            .confirmationDialog("移入回收站？", isPresented: deleteBinding, titleVisibility: .visible) {
                Button("移入回收站", role: .destructive) {
                    if let target = deleteTarget {
                        store.moveToTrash([target.id])
                        selection.remove(target.id)
                    }
                    deleteTarget = nil
                }
                Button("取消", role: .cancel) {
                    deleteTarget = nil
                }
            } message: {
                Text("之后可在「设置 → 回收站」中恢复")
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
            Menu {
                ForEach(SortTime.allCases) { option in
                    Button {
                        settings.sortTime = option
                        settings.persist()
                    } label: {
                        if settings.sortTime == option {
                            Label {
                                Text(LocalizedStringKey(option.label))
                            } icon: {
                                Image(systemName: "checkmark")
                            }
                        } else {
                            Text(LocalizedStringKey(option.label))
                        }
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
            }
            Button {
                showDateRangePicker = true
            } label: {
                Image(systemName: "calendar")
            }
            .accessibilityLabel("时间区间")
            Button {
                path.append(.randomWalk)
            } label: {
                Image(systemName: "shuffle")
            }
            .accessibilityLabel("随机漫步")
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
        return HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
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
                .padding(.vertical, 4)
            }
            viewModeButton
                .padding(.trailing, 16)
        }
        .padding(.leading, 16)
    }

    private var viewModeButton: some View {
        let isList = settings.homeViewMode == .list
        return Button {
            settings.homeViewMode = isList ? .waterfall : .list
            settings.persist()
        } label: {
            Label(
                LocalizedStringKey(isList ? "瀑布" : "列表"),
                systemImage: isList ? "square.grid.2x2" : "list.bullet"
            )
            .font(.caption.weight(.medium))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.accentSoft)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LocalizedStringKey(isList ? "切换到瀑布流" : "切换到列表")))
    }

    // MARK: - List

    private var showsWaterfall: Bool {
        settings.homeViewMode == .waterfall && !isSelecting && trimmedQuery.isEmpty
    }

    @ViewBuilder
    private var noteList: some View {
        let list = filteredNotes
        if showsWaterfall {
            HomeWaterfallView(
                notes: list,
                onSelect: { note in
                    path.append(.note(note.id))
                },
                onDelete: { note in
                    deleteTarget = note
                }
            )
        } else if list.isEmpty {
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
                        noteRow(note)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
        }
    }

    private var selectionBar: some View {
        let allSelected = !filteredNotes.isEmpty && filteredNotes.allSatisfy { selection.contains($0.id) }
        return HStack(spacing: 12) {
            Text(Lf("已选择 %lld 条", selection.count))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Button {
                toggleSelectAll()
            } label: {
                Text(LocalizedStringKey(allSelected ? "取消全选" : "全选"))
                    .font(.subheadline.weight(.medium))
            }
            .disabled(filteredNotes.isEmpty)
            Button(role: .destructive) {
                store.moveToTrash(Array(selection))
                selection.removeAll()
                isSelecting = false
            } label: {
                Label("移入回收站", systemImage: "trash")
                    .font(.subheadline.weight(.medium))
            }
            .disabled(selection.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private func toggleSelectAll() {
        let ids = filteredNotes.map(\.id)
        guard !ids.isEmpty else { return }
        if ids.allSatisfy({ selection.contains($0) }) {
            selection.removeAll()
        } else {
            selection = Set(ids)
        }
    }

    // MARK: - Note row

    @ViewBuilder
    private func noteRow(_ note: Note) -> some View {
        let tagHandler: ((String) -> Void)? = isSelecting ? nil : { tag in
            path.append(.tag(tag))
        }
        let card = NoteCardView(
            note: note,
            isSelecting: isSelecting,
            isSelected: selection.contains(note.id),
            onTagTap: tagHandler,
            highlight: trimmedQuery.isEmpty ? nil : trimmedQuery
        )
        .contentShape(Rectangle())
        .onTapGesture {
            handleTap(note)
        }

        if isSelecting {
            card
        } else {
            card.contextMenu {
                Button {
                    beginComment(note)
                } label: {
                    Label("批注", systemImage: "text.bubble")
                }
                Button {
                    copyNote(note)
                } label: {
                    Label("复制", systemImage: "doc.on.doc")
                }
                Button {
                    shareAsImage(note)
                } label: {
                    Label("分享为图片", systemImage: "photo.on.rectangle")
                }
                Button {
                    exportSingleMarkdown(note)
                } label: {
                    Label("导出 Markdown", systemImage: "square.and.arrow.up")
                }
                Button(role: .destructive) {
                    deleteTarget = note
                } label: {
                    Label("移入回收站", systemImage: "trash")
                }
            }
        }
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let toastText {
            Text(toastText)
                .font(.subheadline)
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.78))
                .clipShape(Capsule())
                .padding(.bottom, isSelecting ? 78 : 132)
                .transition(.opacity)
                .allowsHitTesting(false)
        }
    }

    private var commentPrompt: String {
        guard let target = commentTarget else { return "" }
        if let title = target.title, !title.isEmpty {
            return title
        }
        return String(target.content.prefix(40))
    }

    // MARK: - Actions

    private func beginComment(_ note: Note) {
        commentDraft = ""
        commentTarget = note
    }

    private func sendComment() {
        guard let target = commentTarget else { return }
        store.addComment(noteId: target.id, text: commentDraft)
        commentDraft = ""
        commentTarget = nil
        showToast("已添加批注")
    }

    private func noteShareText(_ note: Note) -> String {
        var parts: [String] = []
        if let title = note.title, !title.isEmpty {
            parts.append(title)
        }
        if !note.content.isEmpty {
            parts.append(note.content)
        }
        return parts.joined(separator: "\n\n")
    }

    private func copyNote(_ note: Note) {
        let text = noteShareText(note)
        guard !text.isEmpty else { return }
        UIPasteboard.general.string = text
        showToast("已复制到剪贴板")
    }

    private func shareAsImage(_ note: Note) {
        let images = note.attachments
            .filter { $0.type == .image }
            .compactMap { store.image(for: $0) }
        if let image = ShareImageRenderer.render(note: note, images: images, autoLink: settings.autoLinkEnabled) {
            shareItem = ShareImageItem(image: image)
        } else {
            showToast("生成图片失败")
        }
    }

    private func exportSingleMarkdown(_ note: Note) {
        let markdown = store.exportMarkdown(for: note)
        guard let data = markdown.data(using: .utf8) else {
            showToast("导出失败：无法编码文本")
            return
        }
        exportFile = ExportFile(data: data)
        let rawName: String
        if let title = note.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            rawName = String(title.prefix(30))
        } else {
            rawName = "IdeaMemo-note"
        }
        let invalid = CharacterSet(charactersIn: "\\/:*?\"<>|\r\n")
        let cleaned = rawName.components(separatedBy: invalid).joined(separator: "_")
        exportName = cleaned.isEmpty ? "IdeaMemo-note" : cleaned
        showExporter = true
    }

    private func showToast(_ text: String) {
        let message = L(text)
        toastText = message
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if toastText == message {
                toastText = nil
            }
        }
    }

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
}
