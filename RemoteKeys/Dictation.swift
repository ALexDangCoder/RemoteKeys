import AVFoundation
import Speech

/// Giữ để nói: `start()` khi chạm nút mic, `stop()` khi thả; chữ cuối cùng trả qua `onText`.
@Observable
final class Dictation {
    private(set) var listening = false
    private(set) var partial = ""
    private(set) var error: String?

    var onText: (String) -> Void = { _ in }

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var delivered = false

    func start() {
        guard !listening else { return }
        error = nil
        partial = ""
        listening = true
        Task { @MainActor in
            guard await Self.authorized() else {
                fail(tr("Cần cho phép Micro và Nhận dạng giọng nói trong Cài đặt"))
                return
            }
            guard listening else { return }  // đã thả tay trong lúc chờ quyền
            begin()
        }
    }

    func stop() {
        guard listening else { return }
        listening = false
        guard request != nil else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        // Chờ kết quả cuối; quá lâu thì gửi bản tạm.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.finish() }
    }

    private func begin() {
        // "voiceLang": 0 theo ngôn ngữ app, 1 tiếng Việt, 2 tiếng Anh.
        let voice = UserDefaults.standard.integer(forKey: "voiceLang")
        let english = voice == 0 ? L10n.english : voice == 2
        let locale = Locale(identifier: english ? "en-US" : "vi-VN")
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            fail(tr("Nhận dạng giọng nói chưa sẵn sàng"))
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.addsPunctuation = true
            self.request = request
            delivered = false

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            // Không có micro (Simulator chưa được cấp mic, máy đang gọi…): installTap sẽ ném NSException.
            guard format.channelCount > 0, format.sampleRate > 0 else {
                self.request = nil
                fail(tr("Không dùng được micro"))
                return
            }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buf, _ in
                request.append(buf)
            }
            engine.prepare()
            try engine.start()

            task = recognizer.recognitionTask(with: request) { [weak self] result, err in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if let result {
                        self.partial = result.bestTranscription.formattedString
                        if result.isFinal { self.finish() }
                    } else if err != nil, !self.listening {
                        self.finish()
                    }
                }
            }
        } catch {
            engine.inputNode.removeTap(onBus: 0)
            request = nil
            fail(error.localizedDescription)
        }
    }

    private func finish() {
        guard !delivered, request != nil else { return }
        delivered = true
        task?.cancel()
        task = nil
        request = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        let text = partial.trimmingCharacters(in: .whitespacesAndNewlines)
        partial = ""
        if !text.isEmpty { onText(text) }
    }

    private func fail(_ message: String) {
        listening = false
        error = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.error = nil }
    }

    private static func authorized() async -> Bool {
        let speech = await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }
}
