import SwiftUI
import UIKit

/// Two-column masonry of notes that contain at least one image (the "瀑布" home mode,
/// mirroring the Android `GalleryItem` grid). Tapping a card opens the note; long press
/// offers moving it to the trash.
struct HomeWaterfallView: View {
    @Environment(NoteStore.self) private var store

    let notes: [Note]
    let onSelect: (Note) -> Void
    let onDelete: (Note) -> Void

    private struct Entry: Identifiable {
        let note: Note
        let cover: UIImage
        let imageCount: Int

        var id: Int64 { note.id }

        /// Aspect ratio clamped so very tall / very wide pictures still read as cards.
        var ratio: CGFloat {
            guard cover.size.height > 0 else { return 1 }
            let value = cover.size.width / cover.size.height
            return min(max(value, 0.62), 1.75)
        }
    }

    private var entries: [Entry] {
        notes.compactMap { note in
            let images = note.attachments.filter { $0.type == .image }
            guard let first = images.first, let cover = store.image(for: first) else { return nil }
            return Entry(note: note, cover: cover, imageCount: images.count)
        }
    }

    var body: some View {
        let items = entries
        if items.isEmpty {
            EmptyStateView(
                icon: "photo.on.rectangle.angled",
                title: "还没有带图片的笔记",
                message: "在笔记里添加图片后，会以瀑布流展示在这里"
            )
        } else {
            ScrollView {
                let columns = split(items)
                HStack(alignment: .top, spacing: 10) {
                    ForEach(Array(columns.enumerated()), id: \.offset) { _, column in
                        LazyVStack(spacing: 10) {
                            ForEach(column) { item in
                                card(item)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
        }
    }

    // MARK: - Card

    private func card(_ item: Entry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(uiImage: item.cover)
                .resizable()
                .aspectRatio(item.ratio, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .clipped()

            VStack(alignment: .leading, spacing: 4) {
                if let title = item.note.title, !title.isEmpty {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                if !item.note.content.isEmpty {
                    Text(item.note.content)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                HStack(spacing: 4) {
                    if item.note.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(Theme.accent)
                    }
                    Text(DateText.relative(item.note.createTime))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if item.imageCount > 1 {
                        Image(systemName: "photo.on.rectangle")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                        Text("\(item.imageCount)")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .padding(10)
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect(item.note)
        }
        .contextMenu {
            Button(role: .destructive) {
                onDelete(item.note)
            } label: {
                Label("移入回收站", systemImage: "trash")
            }
        }
    }

    // MARK: - Layout

    /// Greedy masonry: each card goes to the currently shortest column, estimating its height
    /// from the picture aspect ratio plus room for the caption.
    private func split(_ items: [Entry], count: Int = 2) -> [[Entry]] {
        var columns = Array(repeating: [Entry](), count: count)
        var heights = Array(repeating: CGFloat(0), count: count)
        for item in items {
            var shortest = 0
            for index in 1..<count where heights[index] < heights[shortest] {
                shortest = index
            }
            columns[shortest].append(item)
            heights[shortest] += (1 / max(item.ratio, 0.1)) + 0.42
        }
        return columns
    }
}
