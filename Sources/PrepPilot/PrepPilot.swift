import AppKit
import SwiftUI
import Carbon

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let state = AppModel()
    var window: NSWindow!
    var statusItem: NSStatusItem!
    var hotKey: EventHotKeyRef?
    var handler: EventHandlerRef?
    func applicationDidFinishLaunching(_ notification: Notification) {
        let appMenu = NSMenu()
        let root = NSMenuItem()
        let menu = NSMenu()
        menu.addItem(withTitle: "About PrepPilot", action: #selector(showAbout), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        let opacityReset = menu.addItem(withTitle: "Reset Window Opacity", action: #selector(resetOpacity), keyEquivalent: "0")
        opacityReset.target = self
        opacityReset.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(withTitle: "Hide PrepPilot", action: #selector(hideApp), keyEquivalent: "h").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit PrepPilot", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        root.submenu = menu; appMenu.addItem(root)
        let edit = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.submenu = editMenu; appMenu.addItem(edit); NSApp.mainMenu = appMenu
        window = PrepPilotWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 820), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "PrepPilot"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 670, height: 720)
        window.setFrameAutosaveName("PrepPilotMain")
        window.contentView = NSHostingView(rootView: MainView(state: state))
        window.delegate = self
        window.center()
        state.window = window
        window.alphaValue = CGFloat(state.windowOpacity)
        (NSApp as? PrepPilotApplication)?.arrowCursor = state.arrowCursorController
        (window as? PrepPilotWindow)?.arrowCursor = state.arrowCursorController
        state.captureExclusionController.apply(to: window)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "PrepPilot")
        let status = NSMenu()
        status.addItem(withTitle: "Show / Hide · ⌥ Space", action: #selector(toggleWindow), keyEquivalent: "")
        status.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: "")
        status.addItem(withTitle: "Stop meeting listening", action: #selector(stopListening), keyEquivalent: "")
        status.addItem(.separator())
        status.addItem(withTitle: "Quit PrepPilot", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for item in status.items where item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
        statusItem.menu = status
        if Bundle.main.object(forInfoDictionaryKey: "PrepPilotCursorQA") as? Bool == true {
            window.title = "PrepPilot Cursor QA — simulated listening"
            state.listener.listening = true
            state.notice = "QA only: listening is simulated. No microphone or system audio is being captured."
            if let main = NSApp.mainMenu?.items.first?.submenu {
                let check = main.addItem(withTitle: "Run cursor event check", action: #selector(checkCursorEvent), keyEquivalent: "")
                check.target = self
            }
        } else { installHotkey() }
        showWindow()
        if CommandLine.arguments.contains("--snapshot") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.snapshot() }
        }
    }
    func installHotkey() {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return OSStatus(eventNotHandledErr) }
            MainActor.assumeIsolated { Unmanaged<AppDelegate>.fromOpaque(context).takeUnretainedValue().toggleWindow() }
            return noErr
        }, 1, &type, pointer, &handler)
        let result = RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey), EventHotKeyID(signature: 0x5052504C, id: 1), GetApplicationEventTarget(), 0, &hotKey)
        if result != noErr { state.error = "Option–Space is already in use. Use the PrepPilot menu bar icon to show or hide the window." }
    }
    @objc func checkCursorEvent() {
        guard Bundle.main.object(forInfoDictionaryKey: "PrepPilotCursorQA") as? Bool == true else { return }
        let editor = ChatTextView(frame: NSRect(x: 0, y: 0, width: 250, height: 80))
        editor.forceArrowCursor = true
        let event = NSEvent.enterExitEvent(with: .cursorUpdate, location: NSPoint(x: 10, y: 10), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: 0, userData: nil)!
        NSCursor.iBeam.set()
        editor.cursorUpdate(with: event)
        state.notice = NSCursor.current.isEqual(NSCursor.arrow)
            ? "QA PASS: the chat editor's native cursorUpdate event replaces an I-beam with the normal arrow. Listening remains simulated."
            : "QA FAIL: native cursorUpdate did not set the arrow."
    }
    @objc func showAbout() { NSApp.orderFrontStandardAboutPanel(nil) }
    @objc func showSettings() { showWindow(); state.settings = true }
    @objc func stopListening() { Task { await state.listener.stop() } }
    @objc func resetOpacity() { state.windowOpacity = 1 }
    @objc func hideApp() { state.hideWindow() }
    @objc func toggleWindow() { if !NSApp.isHidden && window.isVisible && NSApp.isActive { state.hideWindow() } else { showWindow() } }
    func showWindow() {
        NSApp.unhide(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showWindow(); return true }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func windowWillClose(_ notification: Notification) { state.cancel(); Task { await state.listener.stop() } }
    func snapshot() {
        guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]), let path = ProcessInfo.processInfo.environment["PREPPILOT_SNAPSHOT"] { try? data.write(to: URL(fileURLWithPath: path)) }
    }
}

@main
struct PrepPilot {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--self-test") {
            Task { @MainActor in
                do { try runSelfTests(); try await runFallbackTests(); print("All PrepPilot self-tests passed."); exit(0) }
                catch { fputs("Self-test failed: \(error)\n", stderr); exit(1) }
            }
            dispatchMain()
        }
        let app = PrepPilotApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}
