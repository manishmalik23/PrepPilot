import AppKit
import SwiftUI

struct ChatInput: NSViewRepresentable {
    @Binding var text: String
    var editable: Bool
    var arrowCursor = false
    var send: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.borderType = .noBorder
        let editor = ChatTextView(frame: .zero)
        editor.minSize = NSSize(width: 0, height: 65)
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isRichText = false
        editor.importsGraphics = false
        editor.drawsBackground = false
        editor.font = .systemFont(ofSize: 14)
        editor.textColor = .labelColor
        editor.insertionPointColor = .labelColor
        editor.textContainerInset = NSSize(width: 4, height: 8)
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = false
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        editor.delegate = context.coordinator
        editor.setAccessibilityLabel("Message. Enter to send, Shift Enter for a new line.")
        scroll.documentView = editor
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let editor = scroll.documentView as? ChatTextView else { return }
        if editor.string != text {
            let selection = editor.selectedRange()
            editor.string = text
            let length = (text as NSString).length
            editor.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
        }
        editor.forceArrowCursor = arrowCursor
        editor.isEditable = editable
        editor.submit = send
    }
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ChatInput
        init(_ parent: ChatInput) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            parent.text = editor.string
        }
    }
}

final class ChatTextView: NSTextView {
    var submit: (() -> Void)?
    var forceArrowCursor = false {
        didSet {
            guard oldValue != forceArrowCursor else { return }
            if let window { window.invalidateCursorRects(for: self) }
            applyArrowCursor()
        }
    }
    private var arrowTracking: NSTrackingArea?
    override func updateTrackingAreas() {
        if let arrowTracking { removeTrackingArea(arrowTracking) }
        super.updateTrackingAreas()
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .cursorUpdate, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        arrowTracking = area
    }
    override func resetCursorRects() {
        if forceArrowCursor { addCursorRect(visibleRect, cursor: .arrow) }
        else { super.resetCursorRects() }
    }
    private func applyArrowCursor() {
        guard forceArrowCursor, let window, window.isVisible, !NSApp.isHidden else { return }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        guard visibleRect.contains(point) else { return }
        ArrowCursorController.setArrow()
    }
    override func cursorUpdate(with event: NSEvent) {
        // AppKit sent this event to our own cursor-tracking area. Do not ask
        // the global window server which window is under the pointer again.
        if forceArrowCursor { ArrowCursorController.setArrow() } else { super.cursorUpdate(with: event) }
    }
    override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); applyArrowCursor() }
    override func mouseMoved(with event: NSEvent) { super.mouseMoved(with: event); applyArrowCursor() }
    override func mouseDown(with event: NSEvent) { defer { applyArrowCursor() }; super.mouseDown(with: event) }
    override func mouseDragged(with event: NSEvent) { defer { applyArrowCursor() }; super.mouseDragged(with: event) }
    override func keyUp(with event: NSEvent) { super.keyUp(with: event); applyArrowCursor() }
    override func keyDown(with event: NSEvent) {
        defer { applyArrowCursor() }
        let flags = event.modifierFlags.intersection([.shift, .command, .control, .option])
        let isReturn = event.keyCode == 36 || event.keyCode == 76
        if isReturn && !hasMarkedText() {
            if flags == .shift { if isEditable { insertNewlineIgnoringFieldEditor(nil) }; return }
            if flags.isEmpty || flags == .command {
                if isEditable && !event.isARepeat { submit?() }
                return
            }
        }
        super.keyDown(with: event)
    }
}
