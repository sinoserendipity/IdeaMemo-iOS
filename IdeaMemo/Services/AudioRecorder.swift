import Foundation
import AVFoundation
import Observation

/// Records AAC audio into a temporary `.m4a` file (mirrors Android `AudioRecorder`).
@Observable
final class AudioRecorder {
    private(set) var isRecording = false
    private(set) var elapsedMs: Int64 = 0

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var fileURL: URL?
    @ObservationIgnored private var startDate: Date?
    @ObservationIgnored private var timer: Timer?

    static let minimumDurationMs: Int64 = 600

    /// Asks for microphone permission (iOS 17+ `AVAudioApplication`).
    static func requestPermission() async -> Bool {
        await AVAudioApplication.requestRecordPermission()
    }

    /// Starts recording. Returns `false` when the audio session or recorder fails to start.
    func start() -> Bool {
        guard !isRecording else { return true }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
        } catch {
            return false
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("record_\(Date.nowMillis).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44100.0,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            AVEncoderBitRateKey: 128000
        ]
        do {
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.prepareToRecord()
            guard recorder.record() else {
                try? FileManager.default.removeItem(at: url)
                return false
            }
            self.recorder = recorder
            self.fileURL = url
            self.startDate = Date()
            self.elapsedMs = 0
            self.isRecording = true
            startTimer()
            return true
        } catch {
            try? FileManager.default.removeItem(at: url)
            return false
        }
    }

    /// Stops recording and returns the temporary file plus its duration. Recordings shorter
    /// than `minimumDurationMs` are discarded and yield `nil`.
    func stop() -> (url: URL, durationMs: Int64)? {
        guard isRecording, let recorder, let url = fileURL else { return nil }
        let duration = elapsedMs
        recorder.stop()
        cleanup()
        guard duration >= Self.minimumDurationMs,
              FileManager.default.fileExists(atPath: url.path) else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return (url, duration)
    }

    /// Cancels recording and deletes the temporary file.
    func cancel() {
        if isRecording {
            recorder?.stop()
        }
        if let url = fileURL {
            try? FileManager.default.removeItem(at: url)
        }
        cleanup()
    }

    private func cleanup() {
        timer?.invalidate()
        timer = nil
        recorder = nil
        fileURL = nil
        startDate = nil
        isRecording = false
        elapsedMs = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self, let start = self.startDate else { return }
            self.elapsedMs = Int64(Date().timeIntervalSince(start) * 1000)
        }
    }
}
