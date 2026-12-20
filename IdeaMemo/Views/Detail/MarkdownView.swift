import SwiftUI

/// Full block-level markdown renderer (see `MarkdownParser` for the supported syntax).
struct MarkdownView: View {
    @Environment(AppSettings.self) private var settings
    let text: String

    private func inline(_ content: String) -> AttributedString {
        MarkdownParser.inline(content, autoLink: settings.autoLinkEnabled)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(MarkdownParser.parse(text).enumerated()), id: \.offset) { pair in
                blockView(pair.element)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let content):
            Text(inline(content))
                .font(.system(size: headingSize(level), weight: .bold))
                .padding(.top, 4)
                .frame(maxWidth: .infinity, alignment: .leading)

        case .paragraph(let content):
            Text(inline(content))
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)

        case .bullet(let content):
            HStack(alignment: .top, spacing: 8) {
                Text("•")
                    .font(.body)
                    .foregroundStyle(Theme.accent)
                Text(inline(content))
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .ordered(let marker, let content):
            HStack(alignment: .top, spacing: 8) {
                Text(marker)
                    .font(.body)
                    .foregroundStyle(Theme.accent)
                Text(inline(content))
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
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

        case .code(let content):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(content)
                    .font(.system(.callout, design: .monospaced))
                    .padding(10)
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
