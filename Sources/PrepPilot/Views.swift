import SwiftUI
import AppKit

private typealias ViewState<Value> = SwiftUI.State<Value>

private let mint = Color(red: 0.55, green: 0.94, blue: 0.74)
private let surface = Color(red: 0.075, green: 0.09, blue: 0.105)

struct MainView: View {
    @ObservedObject var state: AppModel
    @StateObject private var voice = VoiceRecorder()
    @ObservedObject var live: SystemListener
    init(state: AppModel) { self.state = state; self.live = state.listener }
    @ViewState private var clearConfirmation = false
    @ViewState private var showOpacity = false
    var body: some View {
        VStack(spacing: 0) {
            header
            if state.captureExclusion {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "rectangle.dashed.badge.record")
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Experimental capture exclusion requested").font(.caption.bold())
                        Text("Arrow cursor enabled over PrepPilot. Screen-share exclusion is unverified; the window and pointer movement may still be visible.").font(.caption)
                    }
                    Spacer()
                    Button("Turn off") { state.captureExclusion = false }.buttonStyle(.borderless)
                }.foregroundStyle(.orange).padding(12).background(.orange.opacity(0.07))
            }
            Divider().overlay(.white.opacity(0.05))
            HStack(spacing: 12) {
                Picker("Workspace", selection: $state.mode) {
                    ForEach(["Practice", "Coding", "Notes"], id: \.self) { Text($0).tag($0) }
                }.pickerStyle(.segmented).frame(width: 270).disabled(state.busy)
                Spacer()
                Circle().fill(state.hasKey ? mint : .orange).frame(width: 6, height: 6)
                Text(state.busy ? "Thinking…" : state.hasKey ? "Ready" : "Setup needed").font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 24).padding(.vertical, 16)
            ModelSelector(catalog: state.catalog, selection: Binding(get: { state.model }, set: { state.selectModel($0) }), compact: true)
                .disabled(state.busy).padding(.horizontal, 24).padding(.bottom, 10)
            if state.messages.isEmpty { welcome } else { conversation }
            if let notice = state.notice {
                HStack(alignment: .top) {
                    Image(systemName: "arrow.triangle.branch")
                    Text(notice).textSelection(.enabled)
                    Spacer()
                    Button { state.notice = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain)
                }.font(.caption).foregroundStyle(mint).padding(12).background(mint.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 10)).padding(.horizontal, 24).padding(.bottom, 10)
            }
            if let error = state.error {
                HStack(alignment: .top) {
                    Image(systemName: "exclamationmark.circle")
                    Text(error).textSelection(.enabled)
                    Spacer()
                    Button { state.error = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain)
                }.font(.callout).foregroundStyle(Color.orange).padding(12).background(.orange.opacity(0.08)).clipShape(RoundedRectangle(cornerRadius: 10)).padding(.horizontal, 24).padding(.bottom, 10)
            }
            if voice.listening || voice.starting || !voice.transcript.isEmpty || voice.error != nil { voicePanel }
            liveControls
            composer
            HStack {
                Text("Enter to send · Shift+Enter for new line · ⌥ Space to hide")
                Spacer()
                Text(live.listening ? "System audio → Deepgram • Auto-send: \(state.autoSend ? "on" : "off")" : "Session in memory • AI via OpenRouter")
            }.font(.system(size: 10)).foregroundStyle(.secondary).padding(.horizontal, 24).padding(.bottom, 15)
        }
        .frame(minWidth: 650, minHeight: 650)
        .background(surface)
        .preferredColorScheme(.dark)
        .tint(mint)
        .sheet(isPresented: $state.settings) { SettingsView(state: state) }
        .confirmationDialog("Clear this session? This removes the conversation from memory.", isPresented: $clearConfirmation) { Button("Clear session", role: .destructive) { voice.stop(); voice.transcript = ""; state.clear(); Task { await live.stop() } } }
        .onAppear { state.refreshKey() }
        .onDisappear { voice.stop() }
    }
    private var header: some View {
        HStack(spacing: 12) {
            ZStack { RoundedRectangle(cornerRadius: 12).fill(mint.opacity(0.13)); Image(systemName: "sparkles").font(.system(size: 21)).foregroundStyle(mint) }.frame(width: 43, height: 43)
            VStack(alignment: .leading, spacing: 3) {
                Text("PrepPilot").font(.system(size: 19, weight: .semibold, design: .rounded))
                Text("A little clarity. A lot more confidence.").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            Button { state.captureExclusion.toggle() } label: {
                Image(systemName: state.captureExclusion ? "shield.lefthalf.filled" : "shield")
            }.help("Experimental capture exclusion · \(state.captureExclusion ? "requested, unverified" : "off")")
                .accessibilityLabel("Experimental capture exclusion")
                .accessibilityValue(state.captureExclusion ? "Requested, unverified" : "Off")
                .tint(state.captureExclusion ? .orange : mint)
            Button { showOpacity.toggle() } label: { Image(systemName: "circle.lefthalf.filled") }
                .help("Window opacity · \(Int(state.windowOpacity * 100))%")
                .accessibilityLabel("Window opacity")
                .popover(isPresented: $showOpacity) {
                    OpacityControl(state: state).padding(18).frame(width: 290)
                }
            Button { state.hideWindow() } label: { Image(systemName: "eye.slash") }.help("Hide window · Option Space to reopen")
            Button { state.toggleFloating() } label: { Image(systemName: state.floating ? "pin.fill" : "pin") }.help("Keep window on top").tint(state.floating ? mint : .secondary)
            Menu {
                Button("Export conversation…") { state.export() }.disabled(state.messages.isEmpty || state.busy)
                Button("New session…") { clearConfirmation = true }.disabled(state.busy || state.messages.isEmpty)
            } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).frame(width: 24)
            Button { state.settings = true } label: { Image(systemName: "gearshape") }.help("Settings").keyboardShortcut(",", modifiers: .command)
        }.buttonStyle(.borderless).padding(.horizontal, 24).padding(.vertical, 18)
    }
    private var welcome: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer(minLength: 12)
            Text("YOUR SPACE TO PREPARE").font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(2.3).foregroundStyle(mint)
            Text("Think it through.\nFind your next move.").font(.system(size: 38, weight: .semibold, design: .rounded)).tracking(-1)
            Text("Practice an answer, work through a problem, or add a screenshot for a fresh perspective.")
                .font(.system(size: 14)).foregroundStyle(.secondary).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                suggestion("Introduce yourself", icon: "bubble.left.and.bubble.right", prompt: "Tell me about yourself.")
                suggestion("Work through code", icon: "chevron.left.forwardslash.chevron.right", prompt: "Help me practice a coding problem. Start with a medium difficulty problem and guide me with hints.")
                suggestion("Structure my notes", icon: "text.alignleft", prompt: "Help me turn my notes into a clear summary and action items. I'll paste them next.")
            }.padding(.top, 3)
            if !state.hasKey {
                Button { state.settings = true } label: { Label("Connect OpenRouter to get started", systemImage: "key.horizontal") }.buttonStyle(.borderless).foregroundStyle(mint)
            }
            Spacer(minLength: 20)
        }.padding(.horizontal, 32).frame(maxWidth: .infinity, alignment: .leading)
    }
    private func suggestion(_ title: String, icon: String, prompt: String) -> some View {
        Button { state.draft = prompt } label: {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: icon).font(.system(size: 18)).foregroundStyle(mint)
                Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, minHeight: 67, alignment: .leading).padding(14).background(.white.opacity(0.035)).clipShape(RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.07)))
        }.buttonStyle(.plain)
    }
    private func messageCard(_ message: ChatMessage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: message.role == "user" ? "person.crop.circle" : "sparkles")
                Text(message.role == "user" ? "YOU" : "PREPPILOT").tracking(1.5)
                Spacer()
                if message.usedFreeFallback { Text("Free fallback").foregroundStyle(mint) }
                if message.failed { Text("Incomplete").foregroundStyle(.orange) }
                if !message.text.isEmpty {
                    if message.role == "assistant" {
                        Button { state.toggleAnswerPin(message.id) } label: {
                            Image(systemName: state.pinnedAnswerID == message.id ? "pin.fill" : "pin")
                        }.help(state.pinnedAnswerID == message.id ? "Unpin and return to latest" : "Pin this answer while new replies continue")
                    }
                    Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(message.text, forType: .string) } label: { Image(systemName: "doc.on.doc") }.help("Copy message")
                }
            }.buttonStyle(.borderless).font(.system(size: 10, weight: .semibold)).foregroundStyle(message.role == "user" ? Color.secondary : mint)
            if let data = message.image, let image = NSImage(data: data) { Image(nsImage: image).resizable().scaledToFit().frame(maxHeight: 170).clipShape(RoundedRectangle(cornerRadius: 8)) }
            if message.text.isEmpty && !message.failed { ProgressView().controlSize(.small) }
            else { Text(.init(message.text)).font(.system(size: 14)).lineSpacing(6).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
        }.padding(18).background(message.role == "user" ? .white.opacity(0.035) : .clear).clipShape(RoundedRectangle(cornerRadius: 14))
    }
    private var conversation: some View {
        Group {
            if let pinned = state.pinnedAnswer {
                VStack(spacing: 0) {
                    HStack {
                        Label("Pinned answer", systemImage: "pin.fill").foregroundStyle(mint)
                        Spacer()
                        Button { state.returnToLatest() } label: {
                            Label(state.answersAfterPin > 0 ? "\(state.answersAfterPin) new replies · Latest" : "Back to latest", systemImage: "arrow.down")
                        }.buttonStyle(.borderless)
                    }.font(.caption).padding(.horizontal, 32).padding(.vertical, 12)
                    ScrollView { messageCard(pinned).padding(.horizontal, 24).padding(.vertical, 12) }
                        .id(pinned.id)
                    Text(state.busy ? "Answering a new question in the background…" : "New questions still go to AI. Replies stay in your conversation.")
                        .font(.caption).foregroundStyle(.secondary).padding(10)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 24) {
                            ForEach(state.messages) { message in messageCard(message) }
                            Color.clear.frame(height: 1).id("bottom")
                        }.padding(.horizontal, 24).padding(.vertical, 12)
                    }.onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
                        .onChange(of: state.messages.last?.text) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
                        .onChange(of: state.messages.count) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }
        }
    }
    private var voicePanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "waveform").foregroundStyle(voice.listening ? .red : mint)
                Text(voice.starting ? "Requesting microphone access…" : voice.listening ? "Listening to your microphone" : "Transcript").font(.caption.bold())
                Spacer()
                if voice.listening { Button("Stop") { voice.stop() } }
                if !voice.transcript.isEmpty {
                    Button("Add to message") { voice.stop(); state.draft += (state.draft.isEmpty ? "" : "\n") + voice.transcript; voice.transcript = "" }.disabled(state.busy)
                }
                Button { voice.stop(); voice.transcript = ""; voice.error = nil } label: { Image(systemName: "xmark") }
            }.buttonStyle(.borderless)
            if !voice.transcript.isEmpty { ScrollView { Text(voice.transcript).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }.frame(maxHeight: 85) }
            if let error = voice.error { Text(error).foregroundStyle(.orange).font(.caption) }
        }.padding(14).background(mint.opacity(0.06)).clipShape(RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 24).padding(.bottom, 10)
    }
    private var liveControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Circle().fill(live.listening ? Color.red : Color.secondary).frame(width: 7, height: 7)
                Button {
                    if live.listening || live.starting { Task { await live.stop() } }
                    else { voice.stop(); Task { await state.startListening() } }
                } label: { Label(live.starting ? "Connecting…" : live.listening ? "Stop listening" : "Listen to meeting", systemImage: live.listening ? "stop.fill" : "waveform") }.buttonStyle(.borderless)
                Spacer()
                Toggle("Auto-send", isOn: $state.autoSend).toggleStyle(.switch).controlSize(.mini)
                    .onChange(of: state.autoSend) { _, value in UserDefaults.standard.set(value, forKey: "autoSend"); if value { state.drainQueue() } }
                Stepper(value: $state.pauseSeconds, in: 1...10, step: 0.5) { Text("Pause \(state.pauseSeconds, specifier: "%.1f")s").monospacedDigit() }.fixedSize().disabled(live.listening || live.starting)
                    .onChange(of: state.pauseSeconds) { _, value in UserDefaults.standard.set(value, forKey: "pauseSeconds") }
            }.font(.system(size: 11))
            if live.listening { Text("Capturing system playback, not your microphone. You can type below while listening continues. Spoken questions send after the selected silence period when Auto-send is on.").font(.system(size: 10)).foregroundStyle(.secondary) }
            if state.ignoredSpeechCount > 0 {
                Text("\(state.ignoredSpeechCount) acknowledgement-only turn(s) skipped this session").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            if !state.queuedTurns.isEmpty {
                HStack { Text("\(state.queuedTurns.count) captured turn(s) queued"); Spacer(); Button("Review queued text") { state.reviewQueue() }.disabled(state.busy) }.font(.caption)
            }
            if let error = live.error { Text(error).font(.caption).foregroundStyle(.orange).textSelection(.enabled) }

        }.padding(.horizontal, 24).padding(.top, 8)
    }
    private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            if live.listening || !state.liveTranscript.isEmpty || !state.capturedSpeech.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Label("Meeting transcript", systemImage: "waveform").font(.caption.bold())
                        Spacer()
                        if !state.capturedSpeech.isEmpty || (!live.listening && !state.liveTranscript.isEmpty) {
                            Button("Add to my draft") { state.addSpeechToDraft(includeLive: !live.listening) }.buttonStyle(.borderless).font(.caption)
                        }
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 5) {
                            if !state.capturedSpeech.isEmpty { Text(state.capturedSpeech).textSelection(.enabled) }
                            if !state.liveTranscript.isEmpty { Text(state.liveTranscript).foregroundStyle(.secondary).textSelection(.enabled) }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 60).font(.caption)
                    Text(state.autoSend ? "New spoken questions send automatically. Your typed draft stays separate." : "Captured speech is not sent. Add it to your draft when you choose.").font(.system(size: 10)).foregroundStyle(.secondary)
                }.padding(10).background(mint.opacity(0.05)).clipShape(RoundedRectangle(cornerRadius: 9))
            }
            if let data = state.attachment, let image = NSImage(data: data) {
                HStack(alignment: .top) {
                    Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 220, maxHeight: 120).clipShape(RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 6) { Text("Screenshot attached").font(.caption.bold()); Text("Review before sending").font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                    Button { state.attachment = nil } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
                }
            }
            ZStack(alignment: .topLeading) {
                if state.draft.isEmpty { Text("Ask a question, paste a problem, or talk it through…").foregroundStyle(.secondary).padding(.top, 8).padding(.leading, 5).allowsHitTesting(false) }
                ChatInput(text: $state.draft, editable: true, arrowCursor: state.captureExclusion) { state.send() }.frame(height: 65)
            }
            HStack(spacing: 14) {
                Menu {
                    ForEach(Array(NSScreen.screens.enumerated()), id: \.offset) { index, screen in
                        Button("Capture \(screen.localizedName)") {
                            let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
                            state.capture(display: id)
                        }
                    }
                } label: { Label(state.capturing ? "Capturing…" : "Screenshot", systemImage: "viewfinder") }.menuStyle(.borderlessButton).fixedSize().disabled(state.busy || state.capturing)
                Button { if voice.listening { voice.stop() } else { Task { await voice.start() } } } label: { Label(voice.listening ? "Stop" : "Dictate", systemImage: voice.listening ? "stop.circle.fill" : "mic") }.buttonStyle(.borderless).foregroundStyle(voice.listening ? .red : .secondary).disabled(voice.starting || live.listening || live.starting)
                Spacer()
                if state.busy { Button { state.cancel() } label: { Label("Stop", systemImage: "stop.fill") }.buttonStyle(.bordered) }
                else { Button { state.send() } label: { HStack(spacing: 8) { Text("Send"); Image(systemName: "arrow.up") }.font(.system(size: 12, weight: .semibold)).padding(.horizontal, 8).padding(.vertical, 3) }.buttonStyle(.borderedProminent).foregroundStyle(surface).disabled(!state.canSend).keyboardShortcut(.return, modifiers: .command) }
            }.font(.system(size: 12))
        }.padding(16).background(.white.opacity(0.04)).clipShape(RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.1))).padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 12)
    }
}

struct SettingsView: View {
    @ObservedObject var state: AppModel
    @Environment(\.dismiss) private var dismiss
    @ViewState private var key = ""
    @ViewState private var deepgramKey = ""
    @ViewState private var language = "en-US"
    @ViewState private var model = ""
    @ViewState private var answerStyle = "Spoken interview answer"
    @ViewState private var autoFreeFallback = true
    @ViewState private var speechIgnoreEnabled = true
    @ViewState private var speechIgnoreText = ""
    @ViewState private var context = ""
    @ViewState private var error: String?
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 20) {
            HStack { Text("Make it yours").font(.system(size: 25, weight: .semibold, design: .rounded)); Spacer(); Button("Cancel") { dismiss() } }
            Text("Connect your AI, then add a little context.").foregroundStyle(.secondary)
            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    Text("OPENROUTER").font(.caption.bold()).foregroundStyle(mint)
                    SecureField("API key · sk-or-…", text: $key).textFieldStyle(.roundedBorder)
                    ModelSelector(catalog: state.catalog, selection: $model)
                    Toggle("Automatically fall back to free tier", isOn: $autoFreeFallback)
                    Text("Retry once with free models for credit, rate-limit, timeout, or availability errors. Authentication and permission failures are not retried. A partial answer restarts; earlier paid output may still be billed. Free limits still apply.").font(.caption).foregroundStyle(.secondary)
                    Text("Use a vision-capable model for screenshots. Requests go directly to OpenRouter and its model providers. Provider charges and data policies apply.").font(.caption).foregroundStyle(.secondary)
                    Link("Get an OpenRouter API key ↗", destination: URL(string: "https://openrouter.ai/settings/keys")!)
                }.padding(8)
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Text("DEEPGRAM · MEETING AUDIO").font(.caption.bold()).foregroundStyle(mint)
                    SecureField("Deepgram API key", text: $deepgramKey).textFieldStyle(.roundedBorder)
                    Picker("Language", selection: $language) { Text("English (US)").tag("en-US"); Text("English (India)").tag("en-IN"); Text("Multilingual").tag("multi") }.disabled(state.listener.listening)
                    Text("System playback streams to Deepgram while listening. Use headphones to keep your own microphone separate. Pause length can be changed when listening is stopped.").font(.caption).foregroundStyle(.secondary)
                    Link("Get a Deepgram API key ↗", destination: URL(string: "https://console.deepgram.com/")!)
                }.padding(8)
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Text("SPEECH IGNORE PHRASES").font(.caption.bold()).foregroundStyle(mint)
                    Toggle("Skip acknowledgement-only speech before Auto-send", isOn: $speechIgnoreEnabled)
                    Text("One word or phrase per line. Only turns made entirely of these phrases are skipped, including combinations like ‘hmm, okay, got it’. Complete questions and manually sent messages stay intact. Matching ignores case and punctuation and recognizes common elongated filler sounds; it cannot detect vocal tone.")
                        .font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $speechIgnoreText).font(.body).frame(height: 130).padding(5)
                        .background(.white.opacity(0.04)).clipShape(RoundedRectangle(cornerRadius: 8))
                        .accessibilityLabel("Ignored speech phrases, one per line")
                    HStack {
                        Button("Restore predefined phrases") { speechIgnoreText = SpeechIgnore.defaults.joined(separator: "\n") }
                        Spacer()
                        Text("\(SpeechIgnore.phrases(from: speechIgnoreText).count) phrases").font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Click Save settings to apply. Your list and switch are remembered on this Mac after reopening the app. An empty list skips no words. Skipping happens after transcription, so Deepgram usage still applies.").font(.caption).foregroundStyle(.secondary)
                }.padding(8)
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Keys remembered on this Mac", systemImage: "internaldrive")
                    Text("Save once and your keys reload when the app opens. Change a key here, or clear its field and save to remove it. Stored in an unencrypted local file restricted to your macOS account. Keychain is not used.").font(.caption).foregroundStyle(.secondary)
                }.padding(8)
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    Picker("Answer style", selection: $answerStyle) {
                        Text("Natural Indian English").tag("Spoken interview answer")
                        Text("Coaching feedback").tag("Coaching feedback")
                    }
                    Text("Spoken answers use relaxed, natural Indian English with simple wording and short sentences. No forced accent or made-up experience. Add your real background below so answers reflect your experience. Notes mode keeps its summary format.").font(.caption).foregroundStyle(.secondary)
                }.padding(8)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("YOUR BACKGROUND").font(.caption.bold()).foregroundStyle(mint)
                TextEditor(text: $context).font(.body).frame(height: 65).padding(5).background(.white.opacity(0.04)).clipShape(RoundedRectangle(cornerRadius: 8))
                Text("Optional: target role, experience, skills, or the kind of help you want. Saved on this Mac and included with AI requests.").font(.caption).foregroundStyle(.secondary)
            }
            GroupBox { OpacityControl(state: state).padding(8) }
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Experimental capture exclusion", isOn: $state.captureExclusion)
                    Text("Keeps a normal arrow pointer over PrepPilot and requests macOS window exclusion, including new sheets. Starts off each launch. The arrow can still appear in shared video. Modern Teams and Google Meet full-screen sharing may ignore this request. This switch does not detect or confirm whether others can see the app. Test from a second device before relying on it.").font(.caption).foregroundStyle(.secondary)
                }.padding(8)
            }
            Text("For Teams and Google Meet, selected-window sharing remains the more reliable way to keep PrepPilot outside the shared area. Full-screen sharing can capture PrepPilot even when experimental exclusion is on. Conversations and screenshots stay in memory until you clear the session or quit. Dictation uses your microphone and Apple Speech Recognition, which may process audio on Apple’s servers. Screenshots and typed messages go to AI when you click Send. Meeting transcripts also go to AI automatically while Auto-send is on.").font(.caption).foregroundStyle(.secondary)
            if let error { Text(error).foregroundStyle(.orange).font(.caption) }
            HStack { Text("PrepPilot · 0.10.0").font(.caption).foregroundStyle(.secondary); Spacer(); Button("Save settings") { save() }.buttonStyle(.borderedProminent).disabled(state.busy) }
        }.padding(28) }.frame(width: 580, height: 720).background(surface).onAppear { key = KeyStore.read(); model = state.model; context = state.context; deepgramKey = KeyStore.read(account: "deepgram-key"); language = state.language; answerStyle = state.answerStyle; autoFreeFallback = state.autoFreeFallback; speechIgnoreEnabled = state.speechIgnoreEnabled; speechIgnoreText = state.speechIgnorePhrases.joined(separator: "\n"); error = KeyStore.loadError }
    }
    private func save() {
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedModel.isEmpty else { error = "Enter a model ID, such as openai/gpt-4o-mini."; return }
        do {
            try KeyStore.saveKeys(openRouter: key.trimmingCharacters(in: .whitespacesAndNewlines), deepgram: deepgramKey.trimmingCharacters(in: .whitespacesAndNewlines))
            state.saveSpeechIgnore(enabled: speechIgnoreEnabled, text: speechIgnoreText)
            state.autoFreeFallback = autoFreeFallback
            UserDefaults.standard.set(autoFreeFallback, forKey: "autoFreeFallback")
            state.answerStyle = answerStyle
            UserDefaults.standard.set(answerStyle, forKey: "answerStyle")
            state.language = language
            UserDefaults.standard.set(language, forKey: "language")
            state.model = trimmedModel; state.context = context
            UserDefaults.standard.set(trimmedModel, forKey: "model")
            UserDefaults.standard.set(context, forKey: "context")
            state.refreshKey(); state.error = nil; dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

struct OpacityControl: View {
    @ObservedObject var state: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Window opacity").font(.callout.bold())
                Spacer()
                Text("\(Int((state.windowOpacity * 100).rounded()))%").monospacedDigit()
            }
            Slider(value: $state.windowOpacity, in: 0.3...1.0, step: 0.05)
                .accessibilityLabel("Window opacity")
                .accessibilityValue("\(Int((state.windowOpacity * 100).rounded())) percent")
            HStack {
                ForEach([0.3, 0.5, 0.75, 1.0], id: \.self) { level in
                    Button("\(Int(level * 100))%") { state.windowOpacity = level }
                        .buttonStyle(.bordered)
                }
            }
            Text("Applies immediately and is remembered. Settings stays opaque. ⌘⇧0 restores 100%.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
