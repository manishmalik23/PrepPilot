import Foundation
import ScreenCaptureKit
import AVFoundation

struct TranscriptEvent {
    let text: String
    let final: Bool
    let end: Bool
    static func parse(_ data: Data) throws -> TranscriptEvent? {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if object["type"] as? String == "Error" { throw AppFailure(message: object["description"] as? String ?? "Deepgram rejected the audio stream.") }
        if object["type"] as? String == "UtteranceEnd" { return TranscriptEvent(text: "", final: false, end: true) }
        guard object["type"] as? String == "Results" else { return nil }
        let channel = object["channel"] as? [String: Any]
        let alternatives = channel?["alternatives"] as? [[String: Any]]
        return TranscriptEvent(text: alternatives?.first?["transcript"] as? String ?? "", final: object["is_final"] as? Bool ?? false, end: object["speech_final"] as? Bool ?? false)
    }
}

struct TranscriptBuffer {
    private var committed = ""
    private var partial = ""
    mutating func consume(_ event: TranscriptEvent) -> (text: String, turn: String?) {
        if event.final {
            if !event.text.isEmpty { committed += (committed.isEmpty ? "" : " ") + event.text }
            partial = ""
        } else if !event.end { partial = event.text }
        let text = [committed, partial].filter { !$0.isEmpty }.joined(separator: " ")
        if event.end && !committed.isEmpty && partial.isEmpty {
            let turn = committed
            committed = ""; partial = ""
            return (text, turn)
        }
        return (text, nil)
    }
}

// SCStream delivers on one serial queue. Send completion gates the next buffer
// so a slow network cannot create an unbounded backlog of audio tasks.
final class AudioOutput: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let socket: URLSessionWebSocketTask
    let onError: @Sendable (String) -> Void
    private let lock = NSLock()
    private var sending = false
    private var pending: [Data] = []
    private var pendingBytes = 0
    init(socket: URLSessionWebSocketTask, onError: @escaping @Sendable (String) -> Void) { self.socket = socket; self.onError = onError }
    func stream(_ stream: SCStream, didStopWithError error: Error) { onError(error.localizedDescription) }
    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, sample.isValid, let description = sample.formatDescription else { return }
        let format = AVAudioFormat(cmAudioFormatDescription: description)
        let count = sample.numSamples
        guard count > 0, let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)) else { return }
        pcm.frameLength = AVAudioFrameCount(count)
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(count), into: pcm.mutableAudioBufferList) == noErr else { return }
        // ScreenCaptureKit is configured for mono Float32 at 48kHz.
        guard format.channelCount == 1, abs(format.sampleRate - 48000) < 1, let floats = pcm.floatChannelData?[0] else { onError("Unsupported system-audio format. Stop and start listening again."); return }
        var values = [Int16](repeating: 0, count: count)
        for i in 0..<count { values[i] = Int16(max(-1, min(1, floats[i].isFinite ? floats[i] : 0)) * 32767).littleEndian }
        let data = values.withUnsafeBytes { Data($0) }
        lock.lock()
        if sending {
            if pendingBytes + data.count > 288_000 {
                lock.unlock()
                onError("The network cannot keep up with live audio. Listening stopped to avoid missing speech.")
                return
            }
            pending.append(data); pendingBytes += data.count
            lock.unlock()
            return
        }
        sending = true
        lock.unlock()
        transmit(data)
    }
    private func transmit(_ data: Data) {
        socket.send(.data(data)) { [weak self] error in
            guard let self else { return }
            if let error { self.onError(error.localizedDescription); return }
            self.lock.lock()
            let next: Data?
            if self.pending.isEmpty { self.sending = false; next = nil }
            else { next = self.pending.removeFirst(); self.pendingBytes -= next!.count }
            self.lock.unlock()
            if let next { self.transmit(next) }
        }
    }
}

@MainActor
final class SystemListener: ObservableObject {
    @Published var listening = false
    @Published var starting = false
    @Published var transcript = ""
    @Published var error: String?
    var onText: ((String) -> Void)?
    var onTurn: ((String) -> Void)?
    private var buffer = TranscriptBuffer()
    private var stream: SCStream?
    private var output: AudioOutput?
    private var socket: URLSessionWebSocketTask?
    private var reader: Task<Void, Never>?
    private var heartbeat: Task<Void, Never>?
    private var generation = UUID()

    func start(delay: Double, language: String) async {
        guard !starting && !listening else { return }
        error = nil
        let key = KeyStore.read(account: "deepgram-key")
        guard !key.isEmpty else { error = "Add your Deepgram API key in Settings first."; return }
        guard CGPreflightScreenCaptureAccess() else { CGRequestScreenCaptureAccess(); error = "Allow Screen & System Audio Recording in System Settings → Privacy & Security, then reopen PrepPilot if asked."; return }
        starting = true
        let current = UUID(); generation = current
        defer { if generation == current { starting = false } }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard generation == current else { return }
            guard let display = content.displays.first else { throw AppFailure(message: "No display is available for system audio capture.") }
            var url = URLComponents(string: "wss://api.deepgram.com/v1/listen")!
            let ms = Int(max(1, min(10, delay)) * 1000)
            url.queryItems = ["model": "nova-3", "language": language, "encoding": "linear16", "sample_rate": "48000", "channels": "1", "interim_results": "true", "smart_format": "true", "endpointing": String(ms), "utterance_end_ms": String(ms), "vad_events": "true"].map { URLQueryItem(name: $0.key, value: $0.value) }
            var request = URLRequest(url: url.url!)
            request.setValue("Token \(key)", forHTTPHeaderField: "Authorization")
            let ws = URLSession.shared.webSocketTask(with: request)
            socket = ws; ws.resume()
            try await ws.send(.string("{\"type\":\"KeepAlive\"}"))
            guard generation == current else { ws.cancel(with: .goingAway, reason: nil); return }
            let output = AudioOutput(socket: ws) { [weak self] message in
                Task { @MainActor in
                    guard let self, self.generation == current else { return }
                    self.error = "Live audio: " + message; await self.stop()
                }
            }
            self.output = output
            let config = SCStreamConfiguration()
            config.capturesAudio = true
            config.excludesCurrentProcessAudio = true
            config.sampleRate = 48000; config.channelCount = 1
            config.width = 2; config.height = 2
            config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
            let capture = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: config, delegate: output)
            stream = capture
            try capture.addStreamOutput(output, type: .audio, sampleHandlerQueue: DispatchQueue(label: "PrepPilot.audio"))
            buffer = TranscriptBuffer(); transcript = ""
            try await capture.startCapture()
            guard generation == current else { try? await capture.stopCapture(); return }
            listening = true
            heartbeat = Task { [weak self] in
                do {
                    while !Task.isCancelled {
                        try await Task.sleep(for: .seconds(4))
                        try await ws.send(.string("{\"type\":\"KeepAlive\"}"))
                    }
                } catch {
                    guard let self, self.generation == current, !Task.isCancelled else { return }
                    self.error = "Deepgram connection lost: " + error.localizedDescription
                    await self.stop()
                }
            }
            reader = Task { [weak self] in
                do {
                    while !Task.isCancelled {
                        let message = try await ws.receive()
                        let data: Data
                        switch message { case .data(let d): data = d; case .string(let s): data = Data(s.utf8); @unknown default: continue }
                        guard let self, self.generation == current else { return }
                        if let event = try TranscriptEvent.parse(data) { self.apply(event) }
                    }
                } catch {
                    guard let self, self.generation == current, !Task.isCancelled else { return }
                    self.error = "Deepgram connection ended: \(error.localizedDescription). Check the key, credits, and network."
                    await self.stop()
                }
            }
        } catch {
            guard generation == current else { return }
            self.error = error.localizedDescription
            await stop()
        }
    }
    private func apply(_ event: TranscriptEvent) {
        let result = buffer.consume(event)
        transcript = result.text
        onText?(result.text)
        if let turn = result.turn { onTurn?(turn) }
    }
    func stop() async {
        generation = UUID()
        reader?.cancel(); reader = nil
        heartbeat?.cancel(); heartbeat = nil
        socket?.cancel(with: .normalClosure, reason: nil); socket = nil
        let capture = stream; stream = nil
        listening = false; starting = false
        try? await capture?.stopCapture()
        output = nil
    }
}
