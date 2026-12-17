import AppKit
import SwiftUI

/// Frame math for fitting a window to its SwiftUI content. Kept free of
/// AppKit state so tests can check it.
enum WindowFit {
    /// The tallest content height that fits between the top edge of the
    /// content and the bottom of the screen's visible area.
    static func heightLimit(contentTop: CGFloat, visibleFrame: NSRect) -> CGFloat {
        let below = contentTop - visibleFrame.minY
        return max(0, min(below, visibleFrame.height))
    }

    /// The window frame that shows `height` points of content, clamped to
    /// `limit`. `chrome` is the part of the frame outside the content, for
    /// example a title bar. The top edge of `current` stays in place, so a
    /// menu bar panel stays attached to the menu bar and a window does not
    /// jump when it grows or shrinks.
    static func frame(current: NSRect, chrome: CGFloat, height: CGFloat, limit: CGFloat) -> NSRect {
        let total = min(height, limit) + chrome
        return NSRect(
            x: current.minX,
            y: current.maxY - total,
            width: current.width,
            height: total
        )
    }

    /// True when two frame heights differ by more than rounding noise.
    static func needsResize(current: NSRect, fitted: NSRect) -> Bool {
        abs(current.height - fitted.height) >= 0.5
    }
}

/// Resizes the hosting window to `height` whenever the height changes, the
/// window opens again, or something else resizes the window.
///
/// `MenuBarExtra` with the window style keeps an earlier, larger panel
/// size when the content gets shorter, so empty bands show around the
/// content. Setting the frame from the measured height removes the bands.
/// The standalone window uses the same path, so both cap their height at
/// the screen.
struct WindowFitter: NSViewRepresentable {
    let height: CGFloat
    /// Reports the tallest content height that fits on the screen.
    let onLimitChange: (CGFloat) -> Void

    func makeNSView(context: Context) -> FitterView {
        FitterView()
    }

    func updateNSView(_ view: FitterView, context: Context) {
        view.onLimitChange = onLimitChange
        view.height = height
    }
}

final class FitterView: NSView {
    var onLimitChange: ((CGFloat) -> Void)?
    var height: CGFloat = 0 {
        didSet {
            if height != oldValue { fit() }
        }
    }
    private var observers: [NSObjectProtocol] = []
    private var reportedLimit: CGFloat?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        guard let window else { return }
        // Reopening the menu bar panel makes it key and visible again, and
        // that is when an earlier size comes back. A resize by anyone else
        // is corrected on the next turn of the run loop.
        let names: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.didChangeOcclusionStateNotification,
            NSWindow.didResizeNotification,
            NSWindow.didChangeScreenNotification,
        ]
        observers = names.map { name in
            NotificationCenter.default.addObserver(
                forName: name, object: window, queue: .main
            ) { [weak self] _ in
                DispatchQueue.main.async { self?.fit() }
            }
        }
        DispatchQueue.main.async { [weak self] in self?.fit() }
    }

    func fit() {
        guard let window, height > 0 else { return }
        let frame = window.frame
        // SwiftUI windows draw content under the title bar, so the content
        // rect is the whole frame. The layout rect is the part the view gets.
        let layout = window.contentLayoutRect
        let chrome = frame.height - layout.height
        if let visible = (window.screen ?? NSScreen.main)?.visibleFrame {
            let contentTop = frame.minY + layout.maxY
            let limit = WindowFit.heightLimit(contentTop: contentTop, visibleFrame: visible)
            if limit > 0, reportedLimit != limit {
                reportedLimit = limit
                let report = onLimitChange
                DispatchQueue.main.async { report?(limit) }
            }
        }
        let limit = reportedLimit ?? .greatestFiniteMagnitude
        let fitted = WindowFit.frame(current: frame, chrome: chrome, height: height, limit: limit)
        guard WindowFit.needsResize(current: frame, fitted: fitted) else { return }
        window.setFrame(fitted, display: true)
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }
}
