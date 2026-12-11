import AppKit

/// Requests legacy capture exclusion. This is not an enforcement or detection API:
/// ScreenCaptureKit may capture windows even while their sharingType is .none.
@MainActor
final class CaptureExclusion {
    private(set) var enabled = false
    private let originals = NSMapTable<NSWindow, NSNumber>(keyOptions: .weakMemory, valueOptions: .strongMemory)
    private var observers: [NSObjectProtocol] = []

    init() {
        // Sheets and auxiliary windows may appear after the user enables the option.
        // Comparing before assigning avoids an update-notification feedback loop.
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
        // Cursor-only QA builds avoid excluding their window from the test
        // runner's screenshots. This Info key is absent in distributed builds.
        if Bundle.main.object(forInfoDictionaryKey: "PrepPilotCursorQA") as? Bool == true { return }
        enabled = value
        if value {
            for window in NSApp.windows { apply(to: window) }
        } else {
            // Restore each window's original policy, including windows that had
            // a different default. Weak keys do not retain dismissed sheets.
            let windows = originals.keyEnumerator().allObjects.compactMap { $0 as? NSWindow }
            for window in windows {
                if let raw = originals.object(forKey: window), let original = NSWindow.SharingType(rawValue: raw.uintValue) {
                    window.sharingType = original
                }
            }
            originals.removeAllObjects()
        }
    }

    func apply(to window: NSWindow) {
        guard enabled else { return }
        if originals.object(forKey: window) == nil {
            originals.setObject(NSNumber(value: window.sharingType.rawValue), forKey: window)
        }
        if window.sharingType != .none { window.sharingType = .none }
    }

    deinit { for observer in observers { NotificationCenter.default.removeObserver(observer) } }
}
