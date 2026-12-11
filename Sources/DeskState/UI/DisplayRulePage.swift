import DeskStateCore
import SwiftUI

/// Edit when a workspace restores itself as displays change: which monitors must be connected,
/// and whether the MacBook is open. Changes save straight away.
struct DisplayRulePage: View {
    let model: AppModel
    let workspace: Workspace
    @Binding var route: PanelView.Route

    private var id: UUID { workspace.id }

    /// The saved rule, or a blank one with the lid as it is now.
    private var rule: DisplayRule {
        workspace.displayRule ?? DisplayRule(
            monitors: [],
            lid: Hardware.isLaptop ? DisplayRule.current(Displays.current(), isLaptop: true).lid : nil
        )
    }

    var body: some View {
        // Read so the page refreshes when monitors are plugged in or the lid moves.
        let _ = model.displayCount
        let current = Displays.current()

        Page(model: model) {
            NavBar(title: "When Displays Connect") { route = .workspace(id) }
        } content: {
            VStack(spacing: Theme.Space.l) {
                CardSection(footer: explanation) {
                    ToggleRow(
                        title: "Restore Automatically",
                        subtitle: "Move windows back into “\(workspace.name)” when the rule below matches",
                        symbol: "display.2",
                        isOn: Binding(
                            get: { workspace.restoreOnDisplayChange },
                            set: { model.setRestoreOnDisplayChange(id, $0) }
                        )
                    )
                }

                monitorsSection(current)

                if rule.lid != nil || Hardware.isLaptop {
                    lidSection(current)
                }
            }
        }
    }

    /// The rule in words.
    private var explanation: String {
        var text = "Restores when every monitor switched on below is connected"
        switch rule.lid {
        case .open: text += " and your MacBook is open"
        case .closed: text += " and your MacBook is closed"
        case .either, nil: break
        }
        text += ". Other monitors are ignored. If several workspaces match, the one with the most monitors wins."
        if workspace.restoreOnDisplayChange, let owner = model.displayTriggerOwner(for: rule, excluding: id) {
            text += " “\(owner.name)” has the same rule."
        }
        return text
    }

    // MARK: Monitors

    fileprivate struct Entry: Identifiable {
        let monitor: DisplayRule.Monitor
        let isConnected: Bool
        let isInRule: Bool
        var id: String { monitor.uuid }
    }

    /// The rule's monitors (even if unplugged), then any connected monitor not in the rule yet.
    private func entries(_ current: [DisplayInfo]) -> [Entry] {
        let connected = current.filter { $0.isBuiltIn != true }
        let connectedIDs = Set(connected.map(\.uuid))
        let inRule = rule.monitors.map { Entry(monitor: $0, isConnected: connectedIDs.contains($0.uuid), isInRule: true) }
        let new = connected
            .filter { !rule.contains($0.uuid) }
            .map { Entry(monitor: .init(uuid: $0.uuid, name: $0.name), isConnected: true, isInRule: false) }
        return inRule + new
    }

    @ViewBuilder
    private func monitorsSection(_ current: [DisplayInfo]) -> some View {
        let entries = entries(current)
        CardSection(title: "External monitors") {
            if entries.isEmpty {
                InfoRow(symbol: "display", title: "No external monitor", detail: "Connect an external monitor to add it here.")
            } else {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 { RowDivider() }
                    MonitorRow(entry: entry, isOn: Binding(
                        get: { entry.isInRule },
                        set: { setMonitor(entry.monitor, included: $0) }
                    ))
                }
            }
        }
    }

    private func setMonitor(_ monitor: DisplayRule.Monitor, included: Bool) {
        var updated = rule
        if included {
            if !updated.contains(monitor.uuid) { updated.monitors.append(monitor) }
        } else {
            updated.monitors.removeAll { $0.uuid == monitor.uuid }
        }
        model.setDisplayRule(id, updated)
    }

    // MARK: Lid

    /// The MacBook's own lid, shown apart from the monitors: external monitors have no lid.
    private func lidSection(_ current: [DisplayInfo]) -> some View {
        let openNow = current.contains { $0.isBuiltIn == true }
        return CardSection(title: "This MacBook") {
            InfoRow(symbol: "laptopcomputer", title: "MacBook Lid",
                    detail: openNow ? "Your MacBook is open now" : "Your MacBook is closed now")
            Picker("MacBook lid", selection: Binding(
                get: { rule.lid ?? .either },
                set: { lid in
                    var updated = rule
                    updated.lid = lid
                    model.setDisplayRule(id, updated)
                }
            )) {
                Text("Open").tag(DisplayRule.Lid.open)
                Text("Closed").tag(DisplayRule.Lid.closed)
                Text("Either").tag(DisplayRule.Lid.either)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, Theme.Space.s)
            .padding(.bottom, Theme.Space.s)
        }
    }
}

private struct MonitorRow: View {
    let entry: DisplayRulePage.Entry
    @Binding var isOn: Bool

    var body: some View {
        SwitchRow(title: entry.monitor.name, subtitle: status, isOn: $isOn, fadesWhenOff: !entry.isConnected) {
            RowSymbol(name: "display")
        }
    }

    private var status: String {
        switch (entry.isConnected, entry.isInRule) {
        case (true, true): "Connected"
        case (true, false): "Connected, not in this rule"
        case (false, _): "Not connected now"
        }
    }
}
