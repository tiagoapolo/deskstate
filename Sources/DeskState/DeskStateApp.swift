import AppKit
import Carbon
import SwiftUI

@main
struct DeskStateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            PanelView(model: model)
        } label: {
            Image(nsImage: model.isRestoring ? MenuBarIcon.restoringImage : MenuBarIcon.image)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panelWindow: NSWindow?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // deskstate:// links. Registered this early so a link that launched the app is not missed.
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleURLEvent(_:reply:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A regular app: in the Dock and in Command-Tab, as well as in the menu bar.
        // The bundle already is one; this covers `swift run`.
        NSApp.setActivationPolicy(.regular)
        AppModel.shared.start()
        Updater.shared.start()
        #if DEBUG
        if CommandLine.arguments.contains("--demo") { AppModel.shared.loadDemoWorkspaces() }
        if CommandLine.arguments.contains("--preview") {
            showPreviewWindow()
            return
        }
        #endif

        // A login item or a deskstate:// command should run without taking focus.
        let event = NSAppleEventManager.shared().currentAppleEvent
        if event?.eventID == kAEOpenApplication,
           event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue != keyAELaunchedAsLogInItem {
            // Present after AppKit finishes launching the menu bar scene.
            DispatchQueue.main.async { self.showPanelWindow() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanelWindow()
        return false
    }

    private func showPanelWindow() {
        let window: NSWindow
        if let panelWindow, panelWindow.isVisible || panelWindow.isMiniaturized {
            window = panelWindow
            if window.isMiniaturized { window.deminiaturize(nil) }
        } else {
            let tipKey = "hasShownMenuBarTip"
            let showTip = !UserDefaults.standard.bool(forKey: tipKey)
            let panel = PanelView(model: AppModel.shared, showsMenuBarTip: showTip)
            window = Self.makeWindow(panel)
            window.collectionBehavior = .moveToActiveSpace
            window.isReleasedWhenClosed = false
            window.center()
            panelWindow = window
            if showTip { UserDefaults.standard.set(true, forKey: tipKey) }
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    /// A translucent window around the panel. The panel says its own name, so the title bar doesn't.
    private static func makeWindow(_ panel: PanelView) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(
            rootView: panel.background(WindowGlass())
        ))
        window.title = "DeskState"
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isOpaque = false
        window.backgroundColor = .clear
        return window
    }

    #if DEBUG
    /// Debug builds only: `DeskState --preview` shows the menu bar panel in a normal window,
    /// which is quicker to iterate on and can be screenshotted.
    private var previewWindow: NSWindow?

    private func showPreviewWindow() {
        let window = Self.makeWindow(PanelView(model: AppModel.shared))
        window.title = "DeskState Preview"
        window.center()
        window.makeKeyAndOrderFront(nil)
        previewWindow = window
    }
    #endif

    @objc private func handleURLEvent(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let string = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue,
              let url = URL(string: string)
        else { return }
        AppModel.shared.handle(url: url)
    }
}
