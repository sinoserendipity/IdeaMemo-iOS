import SwiftUI

/// Full block-level markdown renderer (see `MarkdownParser` for the supported syntax).
/// Text is selectable; when `onTagTap` is provided, `#tag` tokens inside the body are
/// tappable and report the token (with leading `#`) back to the caller.
struct MarkdownView: View {
    @Environment(AppSettings.self) private var settings
    let text: String
    var onTagTap: ((String) -> Void)? = nil

    private func inline(_ content: String) -> AttributedString {
        MarkdownParser.inline(content, autoLink: settings.autoLinkEnabled, tagLinks: onTagTap != nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(MarkdownParser.parse(text).enumerated()), id: \.offset) { pair in
                blockView(pair.element)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.openURL, OpenURLAction { url in
            if url.scheme == MarkdownParser.tagLinkScheme {
                let tag = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?
                    .first(where: { $0.name == "tag" })?
                    .value
                if let tag, !tag.isEmpty {
                    onTagTap?(tag)
                    return .handled
                }
            }
            return .systemAction
        })
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let content):
            Text(inline(content))
                .font(.system(size: headingSize(level), weight: .bold))
                .padding(.top, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)

        case .paragraph(let content):
            Text(inline(content))
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)

        case .bullet(let content):
            HStack(alignment: .top, spacing: 8) {
                Text("•")
                    .font(.body)
                    .foregroundStyle(Theme.accent)
                Text(inline(content))
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }

        case .checkbox(let checked, let content):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: checked ? "checkmark.square.fill" : "square")
                    .font(.body)
                    .foregroundStyle(checked ? Theme.accent : Color.secondary)
                Text(inline(content))
                    .font(.body)
                    .foregroundStyle(checked ? Color.secondary : Color.primary)
                    .strikethrough(checked, color: .secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }

        case .ordered(let marker, let content):
            HStack(alignment: .top, spacing: 8) {
                Text(marker)
                    .font(.body)
                    .foregroundStyle(Theme.accent)
                Text(inline(content))
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }

        case .quote(let content):
            Text(inline(content))
                .font(.body)
                .foregroundStyle(.secondary)
                .padding(.leading, 12)
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(alignment: .leading) {
                    Rectangle()
                        .fill(Theme.accent)
                        .frame(width: 3)
                }
                .textSelection(.enabled)

        case .code(let content):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(content)
                    .font(.system(.callout, design: .monospaced))
                    .padding(10)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.codeBackground)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

        case .divider:
            Divider()
        }
    }

    private func headingSize(_ level: Int) -> CGFloat {
        switch level {
        case 1: return 24
        case 2: return 21
        case 3: return 19
        default: return 17
        }
    }
}
