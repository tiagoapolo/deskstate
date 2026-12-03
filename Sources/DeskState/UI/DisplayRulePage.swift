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

        VStack(spacing: 10) {
            NavBar(title: "When Displays Connect") { route = .workspace(id) }

            ScrollView {
                VStack(spacing: 14) {
                    GlassSection {
                        ToggleRow(
                            title: "Restore Automatically",
                            subtitle: "Move windows back into “\(workspace.name)” when the rule below matches",
                            symbol: "display.2",
                            color: .teal,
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

                    explanation

                    if workspace.restoreOnDisplayChange,
                       let owner = model.displayTriggerOwner(for: rule, excluding: id) {
                        Text("“\(owner.name)” has the same rule.")
                            .font(.system(size: 10))
                            .foregroundStyle(.orange)
                    }

                    if let status = model.status {
                        StatusToast(status: status)
                    }
                }
                .padding(.bottom, 4)
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
        }
        .animation(.smooth(duration: 0.25), value: model.status)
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
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("External Monitors")
            if entries.isEmpty {
                Text("Connect an external monitor to add it here.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                GlassSection {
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
        return VStack(alignment: .leading, spacing: 6) {
            SectionLabel("This MacBook")
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    IconTile(symbol: "laptopcomputer", color: .indigo, size: 28)
                    RowText(title: "MacBook Lid",
                            subtitle: openNow ? "Your MacBook is open now" : "Your MacBook is closed now")
                    Spacer(minLength: 0)
                }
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
            }
            .padding(10)
            .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    // MARK: Explanation

    private var explanation: some View {
        var text = "Restores when every checked monitor is connected"
        switch rule.lid {
        case .open: text += " and your MacBook is open"
        case .closed: text += " and your MacBook is closed"
        case .either, nil: break
        }
        text += ". Other monitors are ignored. If several workspaces match, the one with the most monitors wins."
        return Text(text)
            .font(.system(size: 10))
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MonitorRow: View {
    let entry: DisplayRulePage.Entry
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Group {
                IconTile(symbol: "display", color: isOn ? .teal : .gray, size: 28)
                RowText(title: entry.monitor.name, subtitle: status)
            }
            .opacity(entry.isConnected || isOn ? 1 : 0.6)
            Spacer(minLength: 4)
            Toggle(entry.monitor.name, isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .onTapGesture { isOn.toggle() }
    }

    private var status: String {
        switch (entry.isConnected, entry.isInRule) {
        case (true, true): "Connected"
        case (true, false): "Connected · not in this rule"
        case (false, _): "Not connected now"
        }
    }
}
