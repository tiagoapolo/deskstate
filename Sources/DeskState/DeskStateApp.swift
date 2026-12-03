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
        // LSUIElement in Info.plist already hides the Dock icon; this covers `swift run`.
        NSApp.setActivationPolicy(.accessory)
        AppModel.shared.start()
        #if DEBUG
        if CommandLine.arguments.contains("--demo") { AppModel.shared.loadDemoWorkspaces() }
        if CommandLine.arguments.contains("--preview") { showPreviewWindow() }
        #endif
    }

    #if DEBUG
    /// Debug builds only: `DeskState --preview` shows the menu bar panel in a normal window,
    /// which is quicker to iterate on and can be screenshotted.
    private var previewWindow: NSWindow?

    private func showPreviewWindow() {
        let window = NSWindow(contentViewController: NSHostingController(rootView: PanelView(model: AppModel.shared)))
        window.title = "DeskState Preview"
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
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
