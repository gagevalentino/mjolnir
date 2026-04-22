import AVFoundation
import Foundation
import Speech

enum SpeechTranscriptionError: LocalizedError {
    case unavailable
    case permissionDenied
    case invalidAudioInput
    case noTranscript

    var errorDescription: String? {
        switch self {
        case .unavailable:
            "Speech recognition is unavailable on this device right now."
        case .permissionDenied:
            "Microphone or speech permission was denied. You can still use the manual text box."
        case .invalidAudioInput:
            "The simulator microphone is not providing valid audio. Use manual text for now, or test speech on a real iPhone."
        case .noTranscript:
            "I did not catch any speech. Try again or type the log manually."
        }
    }
}

protocol SpeechTranscribing: AnyObject {
    var onPartialTranscript: ((String) -> Void)? { get set }
    func startRecording() async throws
    func stopRecording() async throws -> String
}

/// Native Apple speech capture. This is intentionally isolated behind
/// `SpeechTranscribing` so a better recorder or server transcription can replace it.
final class NativeSpeechTranscriptionService: NSObject, SpeechTranscribing {
    var onPartialTranscript: ((String) -> Void)?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var latestTranscript = ""
    private var hasInputTap = false

    func startRecording() async throws {
        guard recognizer?.isAvailable == true else {
            throw SpeechTranscriptionError.unavailable
        }

        let authorized = await requestPermissions()
        guard authorized else {
            throw SpeechTranscriptionError.permissionDenied
        }

        resetCapture()
        latestTranscript = ""

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if #available(iOS 13.0, *) {
            request.requiresOnDeviceRecognition = false
        }
        self.request = request

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw SpeechTranscriptionError.invalidAudioInput
        }

        inputNode.installTap(onBus: 0, bufferSize: 1_024, format: format) { [weak self] buffer, _ in
            self?.request?.append(buffer)
        }
        hasInputTap = true

        task = recognizer?.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            Task { @MainActor in
                if let result {
                    self.latestTranscript = result.bestTranscription.formattedString
                    self.onPartialTranscript?(self.latestTranscript)
                }

                if error != nil {
                    self.resetCapture()
                }
            }
        }

        audioEngine.prepare()
        try audioEngine.start()
    }

    func stopRecording() async throws -> String {
        audioEngine.stop()
        removeInputTapIfNeeded()
        request?.endAudio()

        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        let finalTranscript = latestTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        resetCapture(keepTranscript: true)

        guard !finalTranscript.isEmpty else {
            throw SpeechTranscriptionError.noTranscript
        }

        return finalTranscript
    }

    private func requestPermissions() async -> Bool {
        let speechAllowed = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }

        let microphoneAllowed = await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { allowed in
                continuation.resume(returning: allowed)
            }
        }
        return speechAllowed && microphoneAllowed
    }

    private func resetCapture(keepTranscript: Bool = false) {
        if audioEngine.isRunning {
            audioEngine.stop()
        }

        removeInputTapIfNeeded()
        task?.cancel()
        task = nil
        request = nil

        if !keepTranscript {
            latestTranscript = ""
            onPartialTranscript?("")
        }
    }

    private func removeInputTapIfNeeded() {
        guard hasInputTap else { return }
        audioEngine.inputNode.removeTap(onBus: 0)
        hasInputTap = false
    }
}
