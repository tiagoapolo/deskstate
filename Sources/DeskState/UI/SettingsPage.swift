import SwiftUI

struct SettingsPage: View {
    let model: AppModel
    @Binding var route: PanelView.Route
    private let updater = Updater.shared

    var body: some View {
        Page(model: model) {
            NavBar(title: "Settings") { route = .home }
        } content: {
            VStack(spacing: Theme.Space.l) {
                general
                automaticSave
                updates
                shortcuts
                quit
            }
            .padding(.bottom, Theme.Space.xs)
        }
    }

    private var general: some View {
        CardSection {
            ToggleRow(title: "Launch at Login", symbol: "power", isOn: Binding(
                get: { model.launchAtLogin },
                set: { model.setLaunchAtLogin($0) }
            ))
            RowDivider()
            ActionRow(
                title: "Accessibility Access",
                subtitle: model.isTrusted ? "Allowed" : "Required to move windows",
                symbol: model.isTrusted ? "checkmark.shield" : "hand.raised.fill",
                symbolColor: model.isTrusted ? Theme.good : Theme.warning,
                destination: .outside
            ) { AXAccess.openSettings() }
            RowDivider()
            ActionRow(title: "Show Saved Data", subtitle: "workspaces.json in Finder",
                      symbol: "folder", destination: .outside) { model.revealDataFolder() }
        }
    }

    private var automaticSave: some View {
        CardSection(
            title: "Save automatically",
            footer: "For workspaces with Keep Up to Date on. The layout is saved into the one made for the displays it was on."
        ) {
            momentToggle(.displayDisconnected, title: "When a Display Disconnects",
                         symbol: "display.trianglebadge.exclamationmark")
            RowDivider()
            momentToggle(.lockOrSleep, title: "When the Mac Locks or Sleeps", symbol: "lock")
            RowDivider()
            momentToggle(.logOut, title: "When You Log Out", subtitle: "Also on restart and shut down",
                         symbol: "rectangle.portrait.and.arrow.right")
        }
    }

    private var updates: some View {
        CardSection(title: "App updates") {
            ActionRow(title: "Check for Updates", subtitle: updateStatus,
                      symbol: "arrow.down.circle", destination: .outside) { updater.checkForUpdates() }
                .disabled(!updater.isAvailable || !updater.canCheck)
            RowDivider()
            ToggleRow(title: "Check Automatically", subtitle: "Once a day", symbol: "clock", isOn: Binding(
                get: { updater.checksAutomatically },
                set: { updater.checksAutomatically = $0 }
            ))
            .disabled(!updater.isAvailable)
            RowDivider()
            ToggleRow(title: "Install Automatically", subtitle: "Downloads in the background, installs when DeskState quits",
                      symbol: "square.and.arrow.down", isOn: Binding(
                get: { updater.installsAutomatically },
                set: { updater.installsAutomatically = $0 }
            ))
            .disabled(!updater.isAvailable || !updater.checksAutomatically)
        }
    }

    private var shortcuts: some View {
        CardSection(title: "Shortcuts") {
            InfoRow(symbol: "keyboard", title: "⌃⌘1 – ⌃⌘6", detail: "Restore your first six workspaces from any app")
            RowDivider()
            InfoRow(symbol: "link", title: "deskstate://restore/Name",
                    detail: "Add ?mode=layout or ?mode=apps; deskstate://undo undoes")
        }
    }

    private var quit: some View {
        VStack(spacing: Theme.Space.m) {
            Button {
                NSApp.terminate(nil)
            } label: {
                WideLabel(title: "Quit DeskState")
            }
            .buttonStyle(.panelGlass)
            .controlSize(.large)
            .keyboardShortcut("q")

            Text("DeskState \(updater.version), open source under the MIT License")
                .font(Theme.Text.detail)
                .foregroundStyle(Theme.support)
        }
    }

    private var updateStatus: String {
        if !updater.isAvailable { return "Not available in development builds" }
        if let pending = updater.pendingVersion { return "Version \(pending) is ready to install" }
        guard let lastCheck = updater.lastCheck else { return "Version \(updater.version)" }
        return "Version \(updater.version), checked \(lastCheck.formatted(.relative(presentation: .named)))"
    }

    private func momentToggle(_ moment: AppModel.AutoUpdateMoment, title: String, subtitle: String? = nil,
                              symbol: String) -> some View {
        ToggleRow(title: title, subtitle: subtitle, symbol: symbol, isOn: Binding(
            get: { model.autoUpdateMoments.contains(moment) },
            set: { model.setAutoUpdate(moment, $0) }
        ))
    }
}
