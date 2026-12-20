import SwiftUI

/// Playable audio attachment bar (mirrors Android `AudioPlayerCard`): play/pause button,
/// title + time label, progress line and an optional delete button.
struct AudioPlayerCard: View {
    @Environment(NoteStore.self) private var store
    let attachment: Attachment
    var onDelete: (() -> Void)? = nil

    var body: some View {
        let controller = AudioPlayback.shared
        let isCurrent = controller.playingId == attachment.id
        let duration = isCurrent && controller.durationMs > 0
            ? controller.durationMs
            : store.audioDuration(for: attachment)
        let position = isCurrent ? controller.positionMs : 0
        let progress = duration > 0
            ? min(max(Double(position) / Double(duration), 0), 1)
            : 0

        HStack(spacing: 10) {
            Button {
                controller.toggle(id: attachment.id, url: store.attachmentURL(attachment))
            } label: {
                ZStack {
                    Circle()
                        .fill(Theme.accent.opacity(0.14))
                        .frame(width: 38, height: 38)
                    Image(systemName: isCurrent ? "pause.fill" : "play.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("语音")
                        .font(.system(size: 13))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(timeText(isCurrent: isCurrent, position: position, duration: duration))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.secondary.opacity(0.18))
                        Capsule()
                            .fill(Theme.accent)
                            .frame(width: geo.size.width * progress)
                    }
                }
                .frame(height: 3)
            }

            if let onDelete {
                Button {
                    controller.stopIf(id: attachment.id)
                    onDelete()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.secondary, Color.secondary.opacity(0.15))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.field)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func timeText(isCurrent: Bool, position: Int64, duration: Int64) -> String {
        if isCurrent {
            return "\(AudioTime.format(position)) / \(AudioTime.format(duration))"
        }
        return AudioTime.format(duration)
    }
}
