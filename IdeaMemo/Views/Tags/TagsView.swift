import SwiftUI

private struct TagGroup: Identifiable {
    let parent: String
    let items: [TagSummary]
    var id: String { parent }
}

/// Tag page mirroring Android `TagListPage`: stats header, year card and tag categories
/// grouped by their first-level segment with wrapping pills.
struct TagsView: View {
    @Environment(NoteStore.self) private var store

    @State private var path: [HomeRoute] = []
    @State private var editTarget: TagEditTarget?
    @State private var deleteTarget: String?

    private let statBlue = Color(red: 0.302, green: 0.518, blue: 0.969)
    private let statOrange = Color(red: 0.969, green: 0.518, blue: 0.302)

    private var tags: [TagSummary] {
        store.allTags()
    }

    private var years: [String] {
        store.years()
    }

    private var groupedTags: [TagGroup] {
        var buckets: [String: [TagSummary]] = [:]
        for item in tags {
            let plain = TagParser.plain(item.tag)
            let parent = String(plain.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: true).first ?? Substring(plain))
            buckets[parent, default: []].append(item)
        }
        return buckets.keys.sorted { $0 < $1 }.map { key in
            let items = (buckets[key] ?? []).sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.tag < rhs.tag
            }
            return TagGroup(parent: key, items: items)
        }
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
                if tags.isEmpty && years.isEmpty {
                    EmptyStateView(icon: "number", title: "还没有标签", message: "在笔记正文里输入 #标签 即可自动归类")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            statsHeader
                            if !years.isEmpty {
                                yearCard
                            }
                            ForEach(groupedTags) { group in
                                tagCategoryCard(group)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                    }
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("标签")
            .navigationBarTitleDisplayMode(.inline)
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
            .sheet(item: $editTarget) { target in
                TagEditSheet(tag: target.tag, mode: target.mode)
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

    // MARK: - Stats header

    private var statsHeader: some View {
        HStack(spacing: 12) {
            statItem(value: tags.count, label: "标签", icon: "tag", color: statBlue)
            statItem(value: groupedTags.count, label: "分类", icon: "square.stack.3d.up", color: statOrange)
        }
    }

    private func statItem(value: Int, label: String, icon: String, color: Color) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.1))
                    .frame(width: 40, height: 40)
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(color)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(value)")
                    .font(.system(size: 18, weight: .bold))
                Text(LocalizedStringKey(label))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Year card

    private var yearCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.system(size: 16, weight: .medium))
                Text("年份")
                    .font(.system(size: 16, weight: .bold))
            }
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(years, id: \.self) { year in
                    Button {
                        path.append(.year(year))
                    } label: {
                        Text(year)
                            .font(.system(size: 14, weight: .medium))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Theme.background)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Tag category card

    private func tagCategoryCard(_ group: TagGroup) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(statBlue)
                    .frame(width: 4, height: 16)
                Text(group.parent)
                    .font(.system(size: 16, weight: .bold))
            }
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(group.items) { item in
                    tagPill(item, parent: group.parent)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func tagPill(_ item: TagSummary, parent: String) -> some View {
        let plain = TagParser.plain(item.tag)
        let label: String
        if plain == parent {
            label = plain
        } else if plain.hasPrefix(parent + "/") {
            label = String(plain.dropFirst(parent.count + 1))
        } else {
            label = plain
        }
        return Button {
            path.append(.tag(item.tag))
        } label: {
            HStack(spacing: 4) {
                Text(label)
                    .font(.system(size: 13))
                if item.count > 0 {
                    Text("\(item.count)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(Color.gray.opacity(0.14))
                        .clipShape(Capsule())
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Theme.background)
            .clipShape(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                store.toggleTagPin(item.tag)
            } label: {
                Label {
                    Text(LocalizedStringKey(item.isPinned ? "取消置顶" : "置顶"))
                } icon: {
                    Image(systemName: item.isPinned ? "pin.slash" : "pin")
                }
            }
            Button {
                editTarget = TagEditTarget(tag: item.tag, mode: .hierarchy)
            } label: {
                Label("调整层级", systemImage: "arrow.up.and.down.text.horizontal")
            }
            Button {
                editTarget = TagEditTarget(tag: item.tag, mode: .rename)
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
}
