import AppKit
import DeskStateCore

/// Watches the system for the moments DeskState acts on.
///
/// Restores: wake from sleep and display changes, debounced into one callback.
/// Saves: a display disconnecting, the screen locking, sleep, and log out or shut down, reported
/// at once, since by then there's little time left (or the layout has already changed).
@MainActor
final class TriggerMonitor {
    enum Trigger: Hashable {
        case wake
        case displaysChanged
    }

    struct Handlers {
        /// Debounced restore triggers.
        var restore: @MainActor (Set<Trigger>) -> Void
        /// A moment to save the layout. `before` is the set of displays connected until then.
        var save: @MainActor (_ reason: AutoUpdate.Reason, _ before: [DisplayInfo]) -> Void
        /// macOS is about to rearrange displays; window positions read from now on can't be trusted.
        var displaysWillChange: @MainActor () -> Void
    }

    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var lastDisplays: [DisplayInfo] = []
    private var lastFingerprint = ""
    private var pendingTriggers: Set<Trigger> = []
    private var pendingTask: Task<Void, Never>?
    private var handlers: Handlers?
    private var isReconfigurationCallbackRegistered = false

    func start(_ handlers: Handlers) {
        self.handlers = handlers
        lastDisplays = Displays.current()
        lastFingerprint = DisplayInfo.fingerprint(lastDisplays)

        let workspace = NSWorkspace.shared.notificationCenter
        observe(workspace, NSWorkspace.didWakeNotification) { monitor in
            // Displays and window servers take a moment to settle after wake.
            monitor.note(.wake, after: .seconds(3))
        }
        observe(workspace, NSWorkspace.willSleepNotification) { $0.save(.sleep) }
        observe(workspace, NSWorkspace.willPowerOffNotification) { $0.save(.powerOff) }
        // Switching to another user's session.
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { $0.save(.locked) }
        observe(DistributedNotificationCenter.default(), Notification.Name("com.apple.screenIsLocked")) { $0.save(.locked) }
        observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) { $0.screensChanged() }

        // Arrives before the windows are moved off a disconnected display, unlike the notification above.
        CGDisplayRegisterReconfigurationCallback(Self.reconfigured, Unmanaged.passUnretained(self).toOpaque())
        isReconfigurationCallbackRegistered = true
    }

    func stop() {
        for (center, observer) in observers { center.removeObserver(observer) }
        observers.removeAll()
        pendingTask?.cancel()
        if isReconfigurationCallbackRegistered {
            CGDisplayRemoveReconfigurationCallback(Self.reconfigured, Unmanaged.passUnretained(self).toOpaque())
            isReconfigurationCallbackRegistered = false
        }
    }

    private static let reconfigured: CGDisplayReconfigurationCallBack = { _, flags, info in
        guard flags.contains(.beginConfigurationFlag), let info else { return }
        let monitor = Unmanaged<TriggerMonitor>.fromOpaque(info).takeUnretainedValue()
        if Thread.isMainThread {
            MainActor.assumeIsolated { monitor.handlers?.displaysWillChange() }
        } else {
            DispatchQueue.main.async { MainActor.assumeIsolated { monitor.handlers?.displaysWillChange() } }
        }
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor (TriggerMonitor) -> Void) {
        observers.append((center, center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                action(self)
            }
        }))
    }

    private func save(_ reason: AutoUpdate.Reason) {
        handlers?.save(reason, lastDisplays)
    }

    private func screensChanged() {
        // This also fires for resolution, Dock and menu bar changes; only a new set of displays counts.
        let displays = Displays.current()
        let fingerprint = DisplayInfo.fingerprint(displays)
        guard fingerprint != lastFingerprint else { return }
        let before = lastDisplays
        lastDisplays = displays
        lastFingerprint = fingerprint

        let now = Set(displays.map(\.uuid))
        if before.contains(where: { !now.contains($0.uuid) }) {
            handlers?.save(.displayDisconnected, before)
        }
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
            self.handlers?.restore(fired)
        }
    }
}
