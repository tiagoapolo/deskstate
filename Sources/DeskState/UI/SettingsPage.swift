import SwiftUI

struct SettingsPage: View {
    let model: AppModel
    @Binding var route: PanelView.Route
    private let updater = Updater.shared

    var body: some View {
        VStack(spacing: 10) {
            NavBar(title: "Settings") { route = .home }

            ScrollView {
                content
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var content: some View {
        VStack(spacing: 14) {
            GlassSection {
                ToggleRow(title: "Launch at Login", symbol: "power", color: .green, isOn: Binding(
                    get: { model.launchAtLogin },
                    set: { model.setLaunchAtLogin($0) }
                ))
                RowDivider()
                ActionRow(
                    title: "Accessibility Access",
                    subtitle: model.isTrusted ? "Allowed" : "Required to move windows",
                    symbol: model.isTrusted ? "checkmark.shield.fill" : "hand.raised.fill",
                    color: model.isTrusted ? .green : .orange,
                    showsChevron: true
                ) { AXAccess.openSettings() }
                RowDivider()
                ActionRow(title: "Show Saved Data", subtitle: "workspaces.json in Finder",
                          symbol: "folder.fill", color: .blue, showsChevron: true) { model.revealDataFolder() }
            }

            VStack(alignment: .leading, spacing: 6) {
                SectionLabel("Keep Up to Date")
                GlassSection {
                    momentToggle(.displayDisconnected, title: "When a Display Disconnects",
                                 symbol: "display.trianglebadge.exclamationmark", color: .orange)
                    RowDivider()
                    momentToggle(.lockOrSleep, title: "When the Mac Locks or Sleeps",
                                 symbol: "lock.fill", color: .indigo)
                    RowDivider()
                    momentToggle(.logOut, title: "When You Log Out", subtitle: "Also on restart and shut down",
                                 symbol: "rectangle.portrait.and.arrow.right", color: .red)
                }
                Text("For workspaces with Keep Up to Date on. The layout is saved into the one made for the displays it was on.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 12)
                    .fixedSize(horizontal: false, vertical: true)
            }

            updates

            VStack(alignment: .leading, spacing: 6) {
                SectionLabel("Shortcuts")
                GlassSection {
                    InfoRow(symbol: "keyboard", color: .gray, title: "⌃⌘1 – ⌃⌘6",
                            detail: "Restore your first six workspaces from any app")
                    RowDivider()
                    InfoRow(symbol: "link", color: .gray, title: "deskstate://restore/Name",
                            detail: "Add ?mode=layout or ?mode=apps; deskstate://undo undoes")
                }
            }

            Button {
                NSApp.terminate(nil)
            } label: {
                Text("Quit DeskState")
                    .font(.system(size: 13, weight: .medium))
                    .frame(maxWidth: .infinity)
            }
            .glassButtonStyle()
            .controlSize(.large)
            .keyboardShortcut("q")

            Text("DeskState \(updater.version) · Open source, MIT License")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .padding(.bottom, 4)
    }

    private var updates: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("Updates")
            GlassSection {
                ActionRow(
                    title: "Check for Updates",
                    subtitle: updateStatus,
                    symbol: updater.pendingVersion == nil ? "arrow.triangle.2.circlepath" : "arrow.down.circle.fill",
                    color: .blue,
                    showsChevron: true
                ) { updater.checkForUpdates() }
                .disabled(!updater.isAvailable || !updater.canCheck)
                RowDivider()
                ToggleRow(title: "Check Automatically", subtitle: "Once a day",
                          symbol: "clock.fill", color: .gray, isOn: Binding(
                    get: { updater.checksAutomatically },
                    set: { updater.checksAutomatically = $0 }
                ))
                .disabled(!updater.isAvailable)
                RowDivider()
                ToggleRow(title: "Install Automatically", subtitle: "Downloads in the background, installs when DeskState quits",
                          symbol: "square.and.arrow.down.fill", color: .green, isOn: Binding(
                    get: { updater.installsAutomatically },
                    set: { updater.installsAutomatically = $0 }
                ))
                .disabled(!updater.isAvailable || !updater.checksAutomatically)
            }
        }
    }

    private var updateStatus: String {
        if !updater.isAvailable { return "Not available in development builds" }
        if let pending = updater.pendingVersion { return "Version \(pending) is ready to install" }
        guard let lastCheck = updater.lastCheck else { return "Version \(updater.version)" }
        return "Version \(updater.version) · Checked \(lastCheck.formatted(.relative(presentation: .named)))"
    }

    private func momentToggle(_ moment: AppModel.AutoUpdateMoment, title: String, subtitle: String? = nil,
                              symbol: String, color: Color) -> some View {
        ToggleRow(title: title, subtitle: subtitle, symbol: symbol, color: color, isOn: Binding(
            get: { model.autoUpdateMoments.contains(moment) },
            set: { model.setAutoUpdate(moment, $0) }
        ))
    }
}

private struct InfoRow: View {
    let symbol: String
    let color: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 10) {
            IconTile(symbol: symbol, color: color, size: 28)
            RowText(title: title, subtitle: detail)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
    }
}
