import Foundation
import AVFoundation
import Observation

/// Global audio playback controller: only one recording plays at a time
/// (mirrors Android `AudioPlayback`).
@Observable
final class AudioPlayback {
    static let shared = AudioPlayback()

    private(set) var playingId: String?
    private(set) var positionMs: Int64 = 0
    private(set) var durationMs: Int64 = 0

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var timer: Timer?

    private init() {}

    func toggle(id: String, url: URL) {
        if playingId == id {
            stop()
        } else {
            play(id: id, url: url)
        }
    }

    func play(id: String, url: URL) {
        stop()
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.prepareToPlay()
            guard player.play() else { return }
            self.player = player
            self.playingId = id
            self.positionMs = 0
            self.durationMs = Int64(player.duration * 1000)
            startTimer()
        } catch {
            stop()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        player?.stop()
        player = nil
        playingId = nil
        positionMs = 0
        durationMs = 0
    }

    func stopIf(id: String) {
        if playingId == id {
            stop()
        }
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            guard let self, let player = self.player else { return }
            if player.isPlaying {
                self.positionMs = Int64(player.currentTime * 1000)
            } else {
                // Finished or interrupted.
                self.stop()
            }
        }
    }
}

/// Formats milliseconds as `mm:ss` (or `h:mm:ss`), matching Android `formatDuration`.
enum AudioTime {
    static func format(_ ms: Int64) -> String {
        let totalSeconds = max(ms, 0) / 1000
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%lld:%02lld:%02lld", hours, minutes, seconds)
        }
        return String(format: "%02lld:%02lld", minutes, seconds)
    }
}
