import SwiftUI

/// A card in the home / tag lists. Purely presentational; taps are handled by the parent.
struct NoteCardView: View {
    let note: Note
    var isSelecting: Bool = false
    var isSelected: Bool = false
    /// When provided, tag chips become tappable and report the tag (with leading `#`).
    var onTagTap: ((String) -> Void)? = nil
    /// Search keyword to highlight inside the title and content preview.
    var highlight: String? = nil

    @State private var isExpanded = false

    private var keyword: String? {
        guard let value = highlight?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        return value
    }

    private var imageAttachments: [Attachment] {
        note.attachments.filter { $0.type == .image }
    }

    private var audioAttachments: [Attachment] {
        note.attachments.filter { $0.type == .audio }
    }

    private func highlightedTitle(_ title: String) -> AttributedString {
        guard let keyword else { return AttributedString(title) }
        return SearchHighlight.plain(title, query: keyword)
    }

    private var hasTitle: Bool {
        !(note.title ?? "").isEmpty
    }

    private var isLongContent: Bool {
        note.content.count > 200
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                if isSelecting {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? Theme.accent : Color.secondary)
                        .padding(.top, 1)
                }

                VStack(alignment: .leading, spacing: 6) {
                    if let title = note.title, !title.isEmpty {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            if note.isPinned {
                                Image(systemName: "pin.fill")
                                    .font(.caption)
                                    .foregroundStyle(Theme.accent)
                            }
                            Text(highlightedTitle(title))
                                .font(.headline)
                                .lineLimit(2)
                        }
                    }
                    if !note.content.isEmpty {
                        MarkdownPreviewText(
                            text: note.content,
                            lineLimit: isExpanded ? nil : 8,
                            highlight: keyword
                        )
                    }
                    if isLongContent {
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                isExpanded.toggle()
                            }
                        } label: {
                            Text(LocalizedStringKey(isExpanded ? "收起" : "全文"))
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Theme.accent)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 0)
            }

            if !imageAttachments.isEmpty {
                HStack(spacing: 8) {
                    ForEach(imageAttachments.prefix(3)) { attachment in
                        AttachmentImageView(attachment: attachment, height: 86)
                            .frame(width: 86)
                    }
                    if imageAttachments.count > 3 {
                        Text("+\(imageAttachments.count - 3)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if !audioAttachments.isEmpty {
                VStack(spacing: 6) {
                    ForEach(audioAttachments.prefix(3)) { attachment in
                        AudioPlayerCard(attachment: attachment)
                    }
                }
            }

            if !note.tags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(note.tags.prefix(3), id: \.self) { tag in
                        if let onTagTap {
                            Button {
                                onTagTap(tag)
                            } label: {
                                TagChip(text: TagParser.display(tag))
                            }
                            .buttonStyle(.plain)
                        } else {
                            TagChip(text: TagParser.display(tag))
                        }
                    }
                    if note.tags.count > 3 {
                        Text("+\(note.tags.count - 3)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            HStack(spacing: 12) {
                Text(DateText.relative(note.createTime))
                if note.updateTime > note.createTime + 1000 {
                    Text("更新于 \(DateText.relative(note.updateTime))")
                }
                if !note.comments.isEmpty {
                    Label("\(note.comments.count)", systemImage: "bubble.right")
                }
                if note.isPinned && !hasTitle {
                    Image(systemName: "pin.fill")
                        .foregroundStyle(Theme.accent)
                }
                Spacer(minLength: 0)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isSelected ? Theme.accent : Color.clear, lineWidth: 1.5)
        )
    }
}

/// Compact inline-markdown preview used inside cards.
struct MarkdownPreviewText: View {
    @Environment(AppSettings.self) private var settings
    let text: String
    var lineLimit: Int? = 4
    var highlight: String? = nil

    var body: some View {
        Text(rendered)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(lineLimit)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var rendered: AttributedString {
        var base = MarkdownParser.inline(previewText, autoLink: settings.autoLinkEnabled)
        guard let keyword = highlight?.trimmingCharacters(in: .whitespacesAndNewlines), !keyword.isEmpty else {
            return base
        }
        // Give the whole string an explicit secondary color so highlighted runs (accent)
        // stand out regardless of the view's foregroundStyle.
        base.foregroundColor = Color(uiColor: .secondaryLabel)
        return SearchHighlight.apply(to: base, query: keyword)
    }

    private var previewText: String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count > 600 {
            return String(trimmed.prefix(600))
        }
        return trimmed
    }
}
