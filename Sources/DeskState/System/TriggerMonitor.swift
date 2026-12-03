import AppKit
import DeskStateCore

/// Watches for wake from sleep and display changes, debounced into one callback.
@MainActor
final class TriggerMonitor {
    enum Trigger: Hashable {
        case wake
        case displaysChanged
    }

    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var lastFingerprint = ""
    private var pendingTriggers: Set<Trigger> = []
    private var pendingTask: Task<Void, Never>?
    private var handler: (@MainActor (Set<Trigger>) -> Void)?

    func start(handler: @escaping @MainActor (Set<Trigger>) -> Void) {
        self.handler = handler
        lastFingerprint = DisplayInfo.fingerprint(Displays.current())

        let workspaceCenter = NSWorkspace.shared.notificationCenter
        observers.append((workspaceCenter, workspaceCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                // Displays and window servers take a moment to settle after wake.
                self?.note(.wake, after: .seconds(3))
            }
        }))

        observers.append((NotificationCenter.default, NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.screensChanged()
            }
        }))
    }

    func stop() {
        for (center, observer) in observers { center.removeObserver(observer) }
        observers.removeAll()
        pendingTask?.cancel()
    }

    private func screensChanged() {
        // This also fires for resolution, Dock and menu bar changes; only a new set of displays counts.
        let fingerprint = DisplayInfo.fingerprint(Displays.current())
        guard fingerprint != lastFingerprint else { return }
        lastFingerprint = fingerprint
        note(.displaysChanged, after: .seconds(2))
    }

    private func note(_ trigger: Trigger, after delay: Duration) {
        pendingTriggers.insert(trigger)
        pendingTask?.cancel()
        pendingTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            let fired = self.pendingTriggers
            self.pendingTriggers = []
            self.handler?(fired)
        }
    }
}
