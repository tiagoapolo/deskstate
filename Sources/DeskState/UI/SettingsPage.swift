import SwiftUI

struct SettingsPage: View {
    let model: AppModel
    @Binding var route: PanelView.Route

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        VStack(spacing: 14) {
            NavBar(title: "Settings") { route = .home }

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

            Text("DeskState \(version) · Open source, MIT License")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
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
