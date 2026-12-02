import AVFoundation
import Observation

enum AudioError: LocalizedError {
    case permissionDenied, unavailable, emptyRecording, oversizedRecording
    var errorDescription: String? {
        switch self {
        case .permissionDenied: "Allow microphone access in System Settings → Privacy & Security → Microphone, then try again."
        case .unavailable: "Audio is unavailable. Check your input and output devices."
        case .emptyRecording: "The recording is empty. Please record your answer again."
        case .oversizedRecording: "The answer exceeds the upload limit. Record a shorter answer."
        }
    }
}

/// Owns native audio resources and removes temporary microphone data after use.
@MainActor @Observable
final class InterviewAudio: NSObject {
    private(set) var isRecording = false
    private(set) var isPlaying = false
    private(set) var pendingAudio: Data?
    private(set) var recordingStartedAt: Date?
    private(set) var recordingError: String?
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var fileURL: URL?
    @ObservationIgnored private var latestPlayback: Data?

    var canReplay: Bool { latestPlayback != nil }

    /// Request permission only when the user explicitly starts an answer.
    func startRecording() async throws {
        let allowed = await AVCaptureDevice.requestAccess(for: .audio)
        guard allowed else { throw AudioError.permissionDenied }
        stopPlayback()
        discardRecording()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 24_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 48_000,
        ]
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.delegate = self
        self.recorder = recorder
        fileURL = url
        guard recorder.record(forDuration: 300) else {
            discardRecording()
            throw AudioError.unavailable
        }
        recordingStartedAt = Date()
        isRecording = true
    }

    func finishRecording() {
        guard isRecording else { return }
        recorder?.stop()
        collectRecording()
    }

    /// Keep only the small in-memory answer while waiting for the explicit Send action.
    private func collectRecording() {
        guard isRecording else { return }
        isRecording = false
        recorder = nil
        defer { removeTemporaryFile() }
        do {
            guard let fileURL else { throw AudioError.emptyRecording }
            let data = try Data(contentsOf: fileURL)
            guard data.count > 128 else { throw AudioError.emptyRecording }
            guard data.count <= 6 * 1024 * 1024 else { throw AudioError.oversizedRecording }
            pendingAudio = data
        } catch { recordingError = error.localizedDescription }
    }

    func discardRecording() {
        isRecording = false
        recorder?.stop()
        recorder = nil
        pendingAudio = nil
        recordingStartedAt = nil
        recordingError = nil
        removeTemporaryFile()
    }

    /// A text response remains usable even when a provider fails to synthesize speech.
    func play(base64: String) throws {
        stopPlayback()
        latestPlayback = nil
        guard !base64.isEmpty else { return }
        guard let data = Data(base64Encoded: base64) else { throw AudioError.unavailable }
        latestPlayback = data
        try replay()
    }

    func replay() throws {
        guard let latestPlayback else { return }
        stopPlayback()
        let player = try AVAudioPlayer(data: latestPlayback)
        player.delegate = self
        self.player = player
        guard player.play() else { throw AudioError.unavailable }
        isPlaying = true
    }

    func stopPlayback() {
        player?.stop()
        player = nil
        isPlaying = false
    }

    func reset() {
        discardRecording()
        stopPlayback()
        latestPlayback = nil
    }

    private func removeTemporaryFile() {
        if let fileURL { try? FileManager.default.removeItem(at: fileURL) }
        fileURL = nil
    }
}

extension InterviewAudio: AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        let recorderID = ObjectIdentifier(recorder)
        Task { @MainActor [weak self] in
            // Ignore a callback from a discarded recorder or a previous interview.
            guard let self, let current = self.recorder, ObjectIdentifier(current) == recorderID else { return }
            if !flag { self.recordingError = "Recording was interrupted. Please try again." }
            self.collectRecording()
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let playerID = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, let current = self.player, ObjectIdentifier(current) == playerID else { return }
            self.isPlaying = false
            self.player = nil
        }
    }
}
