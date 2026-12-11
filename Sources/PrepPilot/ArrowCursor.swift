import AppKit

// Kept as the app's principal class for compatibility with earlier builds.
// Cursor correctness no longer depends on NSApplication.shared returning this
// subclass: the main window and chat editor have their own explicit hooks.
@objc(PrepPilotApplication)
final class PrepPilotApplication: NSApplication {
    weak var arrowCursor: ArrowCursorController?
    override func sendEvent(_ event: NSEvent) {
        super.sendEvent(event)
        arrowCursor?.enforce(in: event.window)
    }
}

final class PrepPilotWindow: NSWindow {
    weak var arrowCursor: ArrowCursorController?
    override func sendEvent(_ event: NSEvent) {
        super.sendEvent(event)
        arrowCursor?.enforce(in: self)
    }
}

@MainActor
final class ArrowCursorController {
    private(set) var enabled = false
    private let originals = NSMapTable<NSWindow, NSNumber>(keyOptions: .weakMemory, valueOptions: .strongMemory)
    private var observers: [NSObjectProtocol] = []
    private var eventMonitor: Any?
    private var generation = UUID()

    init() {
        for name in [NSWindow.didUpdateNotification, NSWindow.didBecomeKeyNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                MainActor.assumeIsolated {
                    guard let self, self.enabled, let window = notification.object as? NSWindow else { return }
                    self.apply(to: window)
                }
            })
        }
    }
    func setEnabled(_ value: Bool) {
        guard enabled != value else { return }
        enabled = value
        generation = UUID()
        if value {
            // Local monitors see only this application's events and need no
            // Accessibility/Input Monitoring permission. The deferred pass
            // catches native field editors that update after window dispatch.
            eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .mouseEntered, .mouseExited, .cursorUpdate, .leftMouseDown, .leftMouseUp, .leftMouseDragged, .keyDown, .keyUp]) { [weak self] event in
                guard let self else { return event }
                let window = event.window
                let token = self.generation
                DispatchQueue.main.async { [weak self, weak window] in
                    guard let self, self.generation == token else { return }
                    self.enforce(in: window)
                }
                return event
            }
            for window in NSApp.windows { apply(to: window) }
            enforce()
        } else {
            if let eventMonitor { NSEvent.removeMonitor(eventMonitor); self.eventMonitor = nil }
            for case let window as NSWindow in originals.keyEnumerator() {
                if originals.object(forKey: window)?.boolValue == true {
                    window.enableCursorRects()
                    window.resetCursorRects()
                }
            }
            originals.removeAllObjects()
        }
    }
    private func apply(to window: NSWindow) {
        if originals.object(forKey: window) == nil {
            originals.setObject(NSNumber(value: window.areCursorRectsEnabled), forKey: window)
        }
        if window.areCursorRectsEnabled { window.disableCursorRects() }
    }
    func enforce(in eventWindow: NSWindow? = nil) {
        guard enabled, !NSApp.isHidden else { return }
        let location = NSEvent.mouseLocation
        if let window = eventWindow {
            // Event ownership is reliable even when a shielded/transparent
            // window is omitted from windowNumber(at:)'s hit-test result.
            guard window.isVisible, window.frame.contains(location) else { return }
        } else {
            let hit = NSWindow.windowNumber(at: location, belowWindowWithWindowNumber: 0)
            guard NSApp.windows.contains(where: { $0.windowNumber == hit && $0.isVisible }) else { return }
        }
        Self.setArrow()
    }
    static func setArrow() {
        NSCursor.setHiddenUntilMouseMoves(false)
        // Set unconditionally: AppKit's cached `current` may still be arrow
        // even when a native text editor has installed an I-beam cursor rect.
        NSCursor.arrow.set()
    }
    deinit {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }
}
