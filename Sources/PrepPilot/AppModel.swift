import AppKit
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published private(set) var pinnedAnswerID: UUID?
    var pinnedAnswer: ChatMessage? { messages.first { $0.id == pinnedAnswerID } }
    var answersAfterPin: Int {
        guard let index = messages.firstIndex(where: { $0.id == pinnedAnswerID }) else { return 0 }
        return messages.dropFirst(index + 1).filter { $0.role == "assistant" }.count
    }
    func toggleAnswerPin(_ id: UUID) {
        guard messages.contains(where: { $0.id == id && $0.role == "assistant" && !$0.text.isEmpty }) else { return }
        pinnedAnswerID = pinnedAnswerID == id ? nil : id
    }
    func returnToLatest() { pinnedAnswerID = nil }
    @Published var draft = ""
    @Published var attachment: Data?
    @Published var busy = false
    @Published var capturing = false
    @Published var error: String?
    @Published var notice: String?
    @Published var autoFreeFallback = UserDefaults.standard.object(forKey: "autoFreeFallback") as? Bool ?? true
    @Published var settings = false
    @Published var floating = false
    // Deliberately session-only: enabling a request must never imply a verified
    // protection state after the meeting app or capture backend changes.
    @Published var captureExclusion = false {
        didSet {
            captureExclusionController.setEnabled(captureExclusion)
            arrowCursorController.setEnabled(captureExclusion)
        }
    }
    let captureExclusionController = CaptureExclusion()
    let arrowCursorController = ArrowCursorController()
    @Published var windowOpacity = min(1.0, max(0.3, UserDefaults.standard.object(forKey: "windowOpacity") as? Double ?? 1.0)) {
        didSet {
            window?.alphaValue = CGFloat(windowOpacity)
            UserDefaults.standard.set(windowOpacity, forKey: "windowOpacity")
        }
    }
    @Published var mode = "Practice"
    @Published var answerStyle = UserDefaults.standard.string(forKey: "answerStyle") ?? "Spoken interview answer"
    @Published var hasKey = false
    let catalog = ModelCatalog()
    @Published var model = UserDefaults.standard.string(forKey: "model") ?? "openrouter/free"
    @Published var context = UserDefaults.standard.string(forKey: "context") ?? ""
    @Published var autoSend = UserDefaults.standard.object(forKey: "autoSend") as? Bool ?? true
    @Published var pauseSeconds = UserDefaults.standard.object(forKey: "pauseSeconds") as? Double ?? 2
    @Published var language = UserDefaults.standard.string(forKey: "language") ?? "en-US"
    @Published var queuedTurns: [String] = []
    let listener = SystemListener()
    @Published var liveTranscript = ""
    @Published var capturedSpeech = ""
    @Published var speechIgnoreEnabled: Bool
    @Published var speechIgnorePhrases: [String]
    @Published private(set) var ignoredSpeechCount = 0
    private let speechIgnoreSettings: SpeechIgnoreSettings
    func saveSpeechIgnore(enabled: Bool, text: String) {
        speechIgnoreEnabled = enabled
        speechIgnorePhrases = SpeechIgnore.phrases(from: text)
        speechIgnoreSettings.save(enabled: enabled, phrases: speechIgnorePhrases)
    }
    var window: NSWindow?
    private let readAPIKey: () -> String
    private let streamAttempt: ChatStreamAttempt
    init(preferences: UserDefaults = .standard, readAPIKey: @escaping () -> String = { KeyStore.read() },
         streamAttempt: @escaping ChatStreamAttempt = { request, receive in
             try await AIService.stream(key: request.key, model: request.model, context: request.context, messages: request.messages, mode: request.mode, style: request.style, onDelta: receive)
         }) {
        let savedSpeechIgnore = SpeechIgnoreSettings(store: preferences)
        self.speechIgnoreSettings = savedSpeechIgnore
        self.speechIgnoreEnabled = savedSpeechIgnore.enabled
        self.speechIgnorePhrases = savedSpeechIgnore.phrases
        self.readAPIKey = readAPIKey
        self.streamAttempt = streamAttempt
        listener.onText = { [weak self] text in self?.liveTranscript = text }
        listener.onTurn = { [weak self] text in
            guard let self else { return }
            self.liveTranscript = ""
            if self.autoSend {
                if self.speechIgnoreEnabled && SpeechIgnore.matches(text, phrases: self.speechIgnorePhrases) {
                    self.ignoredSpeechCount += 1
                    return
                }
                self.queuedTurns.append(text)
                self.drainQueue()
            } else {
                self.capturedSpeech += (self.capturedSpeech.isEmpty ? "" : "\n") + text
            }
        }
    }
    func addSpeechToDraft(includeLive: Bool = false) {
        let text = [capturedSpeech, includeLive ? liveTranscript : ""].filter { !$0.isEmpty }.joined(separator: "\n")
        guard !text.isEmpty else { return }
        draft += (draft.isEmpty ? "" : "\n") + text
        capturedSpeech = ""
        if includeLive { liveTranscript = "" }
    }
    func hideWindow() {
        // orderOut alone leaves the app active and can retain its text cursor.
        // Relinquish all editor focus before hiding the whole application so
        // macOS gives keyboard/cursor ownership back to the previous app.
        for appWindow in NSApp.windows {
            appWindow.makeFirstResponder(nil)
            if let content = appWindow.contentView { appWindow.invalidateCursorRects(for: content) }
        }
        NSCursor.arrow.set()
        NSApp.hide(nil)
    }
    func startListening() async {
        if autoSend && readAPIKey().isEmpty { settings = true; error = "Add your OpenRouter key before enabling automatic answers."; return }
        liveTranscript = ""
        await listener.start(delay: pauseSeconds, language: language)
    }
    func drainQueue() {
        guard autoSend && !busy && !capturing && error == nil && !queuedTurns.isEmpty else { return }
        guard !readAPIKey().isEmpty && !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { autoSend = false; error = "Automatic sending paused: add your OpenRouter key. Captured turns remain queued."; return }
        let currentDraft = draft
        let currentAttachment = attachment
        let turn = queuedTurns.removeFirst()
        draft = turn
        attachment = nil
        send()
        if !busy { queuedTurns.insert(turn, at: 0) }
        draft = currentDraft
        attachment = currentAttachment
    }
    func reviewQueue() {
        guard !busy else { return }
        draft = (queuedTurns + [draft]).filter { !$0.isEmpty }.joined(separator: "\n\n")
        queuedTurns = []
    }
    private var operation: Task<Void, Never>?
    var canSend: Bool { !busy && !capturing && (!draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || attachment != nil) }
    func selectModel(_ value: String) {
        guard !busy else { return }
        model = value
        notice = nil
        UserDefaults.standard.set(value, forKey: "model")
    }
    func refreshKey() { hasKey = !readAPIKey().isEmpty; if let detail = KeyStore.loadError { error = detail } }
    func send() {
        guard canSend else { return }
        let key = readAPIKey()
        guard !key.isEmpty else { settings = true; error = "Add your OpenRouter API key to start chatting."; return }
        guard !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { settings = true; error = "Enter a model ID in Settings."; return }
        if (attachment != nil || messages.contains(where: { $0.image != nil })), let selected = catalog.model(model), !selected.supportsImages {
            error = "This conversation contains a screenshot. Choose a model labeled Vision, or start a new text-only session."
            autoSend = false
            return
        }
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        messages.append(ChatMessage(role: "user", text: text.isEmpty ? "Explain this screenshot and help me understand it." : text, image: attachment))
        draft = ""
        attachment = nil
        let history = messages
        let answer = ChatMessage(role: "assistant", text: "")
        messages.append(answer)
        busy = true
        error = nil
        let requestModel = model
        let requestContext = context
        let fallbackEnabled = autoFreeFallback
        let requestMode = mode
        let requestStyle = answerStyle
        operation = Task { [self] in
            defer { busy = false; operation = nil; drainQueue() }
            do {
                _ = try await FreeFallback.stream(primary: requestModel, enabled: fallbackEnabled, onFallback: { [weak self] cause in
                    guard let self, let index = self.messages.firstIndex(where: { $0.id == answer.id }) else { return }
                    self.messages[index].text = ""
                    self.messages[index].usedFreeFallback = true
                    // Use free tier for subsequent queued questions in this session.
                    // Preserve the user's saved preferred model for the next launch.
                    self.model = FreeFallback.model
                    let reason = (cause as? APIRequestFailure)?.status == 402 ? "The selected model ran out of credits or reached a spending limit." : "The selected model could not complete the reply."
                    self.notice = reason + " Retrying this question with free tier. Free tier will stay active for this session; select another model to switch back."
                }, onDelta: { [weak self] text in
                    guard let self, let index = self.messages.firstIndex(where: { $0.id == answer.id }) else { return }
                    self.messages[index].text += text
                }, attempt: { target, receive in
                    try await streamAttempt(ChatRequest(key: key, model: target, context: requestContext, messages: history, mode: requestMode, style: requestStyle), receive)
                })
            } catch {
                if Task.isCancelled || (error as? URLError)?.code == .cancelled {
                    if let index = messages.firstIndex(where: { $0.id == answer.id }), messages[index].text.isEmpty { messages.remove(at: index) }
                } else {
                    self.error = error.localizedDescription
                    self.autoSend = false
                    if let index = messages.firstIndex(where: { $0.id == answer.id }) { messages[index].failed = true }
                }
            }
        }
    }
    func cancel() { autoSend = false; operation?.cancel() }
    func clear() { guard !busy else { return }; messages = []; ignoredSpeechCount = 0; pinnedAnswerID = nil; error = nil; notice = nil; attachment = nil; queuedTurns = []; draft = ""; liveTranscript = ""; capturedSpeech = "" }
    func toggleFloating() { floating.toggle(); window?.level = floating ? .floating : .normal }
    func capture(display: CGDirectDisplayID) {
        guard !capturing && !busy else { return }
        capturing = true
        error = nil
        let wasVisible = window?.isVisible ?? false
        window?.orderOut(nil)
        Task {
            defer { capturing = false; if wasVisible { window?.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) } }
            do { try await Task.sleep(for: .milliseconds(250)); attachment = try await captureDisplay(display) }
            catch { self.error = error.localizedDescription }
        }
    }
    func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "PrepPilot-session.txt"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let text = messages.map { "\($0.role == "user" ? "YOU" : "PREPPILOT")\($0.failed ? " (incomplete)" : "")\n\($0.text)\($0.image != nil ? "\n[Screenshot attached]" : "")" }.joined(separator: "\n\n──────────\n\n")
        do { try text.write(to: url, atomically: true, encoding: .utf8) }
        catch { self.error = error.localizedDescription }
    }
}
