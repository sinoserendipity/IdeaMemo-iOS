import SwiftUI
import UIKit

/// Fixed light "paper card" used to render a note into a shareable image.
/// It deliberately ignores the app theme so shared images always look the same.
struct ShareCardView: View {
    let note: Note
    let images: [UIImage]
    var autoLink: Bool = true

    private let ink = Color(red: 0.13, green: 0.12, blue: 0.11)
    private let subInk = Color(red: 0.45, green: 0.43, blue: 0.41)
    private let brand = Color(red: 0.93, green: 0.45, blue: 0.24)
    private let brandDeep = Color(red: 0.84, green: 0.33, blue: 0.14)
    private let paper = Color(red: 1.0, green: 0.985, blue: 0.97)
    private let hairline = Color(red: 0.90, green: 0.88, blue: 0.85)

    private static let maxCharacters = 1200
    private static let maxImages = 3

    private var displayContent: String {
        let trimmed = note.content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > Self.maxCharacters else { return trimmed }
        return String(trimmed.prefix(Self.maxCharacters)) + "…"
    }

    private var displayImages: [UIImage] {
        Array(images.prefix(Self.maxImages))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if let title = note.title, !title.isEmpty {
                Text(title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !displayContent.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(MarkdownParser.parse(displayContent).enumerated()), id: \.offset) { pair in
                        blockView(pair.element)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !displayImages.isEmpty {
                VStack(spacing: 10) {
                    ForEach(displayImages.indices, id: \.self) { index in
                        Image(uiImage: displayImages[index])
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }

            if !note.tags.isEmpty {
                Text(note.tags.map { TagParser.display($0) }.joined(separator: "   "))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(brand)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Rectangle()
                .fill(hairline)
                .frame(height: 1)

            HStack(alignment: .center) {
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(brand)
                        .frame(width: 18, height: 18)
                        .overlay(
                            Text("#")
                                .font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(.white)
                        )
                    Text("IdeaMemo")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(subInk)
                }
                Spacer(minLength: 8)
                Text(DateText.day(note.createTime))
                    .font(.system(size: 11))
                    .foregroundStyle(subInk)
            }
        }
        .padding(22)
        .frame(width: 332, alignment: .leading)
        .background(paper)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(14)
        .background(
            LinearGradient(
                colors: [brand, brandDeep],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(DateText.full(note.createTime))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(subInk)
            Spacer(minLength: 8)
            if note.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(brand)
            }
            Text("灵感卡片")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(brand)
        }
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let content):
            Text(MarkdownParser.inline(content, autoLink: autoLink))
                .font(.system(size: headingSize(level), weight: .bold))
                .foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

        case .paragraph(let content):
            Text(MarkdownParser.inline(content, autoLink: autoLink))
                .font(.system(size: 15))
                .lineSpacing(5)
                .foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

        case .bullet(let content):
            HStack(alignment: .top, spacing: 7) {
                Text("•")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(brand)
                Text(MarkdownParser.inline(content, autoLink: autoLink))
                    .font(.system(size: 15))
                    .lineSpacing(5)
                    .foregroundStyle(ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .checkbox(let checked, let content):
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: checked ? "checkmark.square.fill" : "square")
                    .font(.system(size: 14))
                    .foregroundStyle(checked ? brand : subInk)
                Text(MarkdownParser.inline(content, autoLink: autoLink))
                    .font(.system(size: 15))
                    .lineSpacing(5)
                    .foregroundStyle(checked ? subInk : ink)
                    .strikethrough(checked, color: subInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .ordered(let marker, let content):
            HStack(alignment: .top, spacing: 7) {
                Text(marker)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(brand)
                Text(MarkdownParser.inline(content, autoLink: autoLink))
                    .font(.system(size: 15))
                    .lineSpacing(5)
                    .foregroundStyle(ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .quote(let content):
            Text(MarkdownParser.inline(content, autoLink: autoLink))
                .font(.system(size: 14))
                .lineSpacing(4)
                .foregroundStyle(subInk)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 10)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(alignment: .leading) {
                    Rectangle()
                        .fill(brand)
                        .frame(width: 3)
                }

        case .code(let content):
            Text(content)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(red: 0.95, green: 0.94, blue: 0.92))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

        case .divider:
            Rectangle()
                .fill(hairline)
                .frame(height: 1)
        }
    }

    private func headingSize(_ level: Int) -> CGFloat {
        switch level {
        case 1: return 19
        case 2: return 17
        case 3: return 16
        default: return 15
        }
    }
}

/// Renders `ShareCardView` into a high-resolution `UIImage`.
@MainActor
enum ShareImageRenderer {
    static func render(note: Note, images: [UIImage], autoLink: Bool) -> UIImage? {
        let card = ShareCardView(note: note, images: images, autoLink: autoLink)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

/// Wrapper so the rendered image can drive `.sheet(item:)`.
struct ShareImageItem: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// Hosts `UIActivityViewController` (AirDrop / 保存图片 / 微信 etc.).
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
