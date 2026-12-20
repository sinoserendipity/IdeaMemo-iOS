import SwiftUI

/// flomo-style recording bar: blinking red dot, elapsed timer, animated waveform and
/// cancel / finish buttons (mirrors Android `RecordingBar`).
struct RecordingBar: View {
    let elapsedMs: Int64
    let onCancel: () -> Void
    let onFinish: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            TimelineView(.animation(minimumInterval: 1.0 / 12.0)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let alpha = 0.35 + 0.65 * abs(sin(t * 3.2))
                Circle()
                    .fill(Color(red: 0.9, green: 0.22, blue: 0.21))
                    .frame(width: 9, height: 9)
                    .opacity(alpha)
            }
            .frame(width: 9, height: 9)

            Text(AudioTime.format(elapsedMs))
                .font(.system(size: 15, design: .monospaced))

            RecordingWaveform()
                .frame(maxWidth: .infinity)
                .frame(height: 24)

            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)

            Button(action: onFinish) {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Theme.accent)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }
}

/// Animated sine-wave bars drawn on a `Canvas`.
struct RecordingWaveform: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { context in
            let phase = context.date.timeIntervalSinceReferenceDate * 4.5
            Canvas { ctx, size in
                let barCount = 22
                let gap = size.width / CGFloat(barCount * 2)
                let barWidth = gap
                let centerY = size.height / 2
                let maxHeight = size.height * 0.92
                for index in 0..<barCount {
                    let wave = (sin(phase + Double(index) * 0.55) + 1) / 2
                    let barHeight = min(maxHeight * CGFloat(0.18 + 0.82 * wave), size.height)
                    let left = CGFloat(index) * (barWidth + gap)
                    let rect = CGRect(x: left, y: centerY - barHeight / 2, width: barWidth, height: barHeight)
                    let path = Path(roundedRect: rect, cornerRadius: barWidth / 2)
                    ctx.fill(path, with: .color(Theme.accent.opacity(0.55 + 0.45 * wave)))
                }
            }
        }
    }
}
