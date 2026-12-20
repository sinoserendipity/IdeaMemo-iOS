import SwiftUI
import UIKit

private struct GalleryPhoto: Identifiable {
    let id: String
    let image: UIImage
    let date: Int64
    let noteId: Int64
}

private struct GallerySection: Identifiable {
    let id: String
    let photos: [GalleryPhoto]
}

/// All note pictures grouped by month (`yyyy-MM`, newest first) in a two-column masonry
/// waterfall. Tapping a picture opens the full-screen viewer (paging, date, save to album).
struct GalleryView: View {
    @Environment(NoteStore.self) private var store

    @State private var sections: [GallerySection] = []
    @State private var viewerTarget: ImageViewerTarget?

    private static let monthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM"
        return formatter
    }()

    var body: some View {
        Group {
            if sections.isEmpty {
                EmptyStateView(
                    icon: "photo.on.rectangle.angled",
                    title: "暂无图片",
                    message: "添加笔记时上传图片即可在相册中查看"
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(sections) { section in
                            VStack(alignment: .leading, spacing: 8) {
                                sectionHeader(section.id)
                                waterfall(section.photos)
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("相册浏览")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            buildSections()
        }
        .fullScreenCover(item: $viewerTarget) { target in
            ImageViewer(target: target)
        }
    }

    // MARK: - Data

    private func buildSections() {
        var grouped: [String: [GalleryPhoto]] = [:]
        let notes = store.activeNotes.sorted { $0.createTime > $1.createTime }
        for note in notes {
            for attachment in note.attachments where attachment.type == .image {
                guard let image = store.image(for: attachment) else { continue }
                let key = Self.monthFormatter.string(from: Date(millis: note.createTime))
                let photo = GalleryPhoto(
                    id: "\(note.id)-\(attachment.id)",
                    image: image,
                    date: note.createTime,
                    noteId: note.id
                )
                grouped[key, default: []].append(photo)
            }
        }
        let keys = grouped.keys.sorted(by: >)
        var result: [GallerySection] = []
        for key in keys {
            if let photos = grouped[key] {
                result.append(GallerySection(id: key, photos: photos))
            }
        }
        sections = result
    }

    // MARK: - Subviews

    private func sectionHeader(_ title: String) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Theme.accent)
                .frame(width: 4, height: 16)
            Text(title)
                .font(.system(size: 18, weight: .bold))
            Spacer()
        }
        .padding(.horizontal, 4)
    }

    private func waterfall(_ photos: [GalleryPhoto]) -> some View {
        let columns = splitColumns(photos)
        return HStack(alignment: .top, spacing: 4) {
            ForEach(Array(columns.enumerated()), id: \.offset) { _, column in
                VStack(spacing: 4) {
                    ForEach(column) { photo in
                        photoCell(photo, all: photos)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func photoCell(_ photo: GalleryPhoto, all: [GalleryPhoto]) -> some View {
        let ratio = displayRatio(photo.image)
        return Image(uiImage: photo.image)
            .resizable()
            .aspectRatio(ratio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture {
                openViewer(all: all, photo: photo)
            }
    }

    // MARK: - Layout helpers

    private func displayRatio(_ image: UIImage) -> CGFloat {
        guard image.size.height > 0 else { return 1 }
        let ratio = image.size.width / image.size.height
        return min(max(ratio, 0.55), 1.8)
    }

    /// Greedy masonry: each picture goes to the currently shortest column.
    private func splitColumns(_ photos: [GalleryPhoto], count: Int = 2) -> [[GalleryPhoto]] {
        var columns = Array(repeating: [GalleryPhoto](), count: count)
        var heights = Array(repeating: CGFloat(0), count: count)
        for photo in photos {
            var shortest = 0
            for i in 1..<count where heights[i] < heights[shortest] {
                shortest = i
            }
            columns[shortest].append(photo)
            let ratio = displayRatio(photo.image)
            heights[shortest] += 1 / max(ratio, 0.1)
        }
        return columns
    }

    // MARK: - Actions

    private func openViewer(all: [GalleryPhoto], photo: GalleryPhoto) {
        guard let index = all.firstIndex(where: { $0.id == photo.id }) else { return }
        let images = all.map(\.image)
        let dates = all.map { DateText.full($0.date) }
        viewerTarget = ImageViewerTarget(images: images, startIndex: index, dates: dates)
    }
}
