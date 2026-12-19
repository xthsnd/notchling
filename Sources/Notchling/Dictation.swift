import AVFoundation
import Foundation
import Speech

/// Hungarian voice dictation for the Claude input.
@Observable @MainActor
final class Dictation {
    var isRecording = false
    var error: String?
    @ObservationIgnored var onText: (String) -> Void = { _ in }
    @ObservationIgnored var onFinal: () -> Void = {}

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?

    func toggle() {
        if isRecording { stop() } else { Task { await start() } }
    }

    private func start() async {
        error = nil
        guard await Self.authorize() else {
            error = tr("Allow Speech Recognition in System Settings.", "Engedélyezd a beszédfelismerést a Rendszerbeállításokban.")
            return
        }
        let locale = Locale(identifier: Loc.shared.lang == .hu ? "hu-HU" : "en-US")
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            error = tr("Speech recognition is unavailable right now.", "A beszédfelismerés most nem elérhető.")
            return
        }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        request = req
        do {
            try Self.installTap(engine: engine, request: req)
            engine.prepare()
            try engine.start()
        } catch {
            self.error = tr("Can't access the microphone.", "Nem érem el a mikrofont.")
            return
        }
        isRecording = true
        task = Self.recognize(recognizer: recognizer, request: req) { [weak self] text, final in
            Task { @MainActor in
                guard let self, self.isRecording else { return }
                if let text { self.onText(text) }
                if final { self.stop(); self.onFinal() }
            }
        }
    }

    func stop() {
        guard isRecording else { return }
        isRecording = false
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.finish()
        request = nil
        task = nil
    }

    // Non-isolated helpers: their callbacks run on background threads.
    nonisolated private static func authorize() async -> Bool {
        await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
    }

    nonisolated private static func installTap(engine: AVAudioEngine, request: SFSpeechAudioBufferRecognitionRequest) throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
    }

    nonisolated private static func recognize(recognizer: SFSpeechRecognizer, request: SFSpeechAudioBufferRecognitionRequest,
                                              handler: @escaping @Sendable (String?, Bool) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            handler(result?.bestTranscription.formattedString, (result?.isFinal ?? false) || error != nil)
        }
    }
}
