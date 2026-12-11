import DeskStateCore
import SwiftUI

/// One workspace on the home page: what it looks like, and a button for each way to restore it.
/// Only the buttons do something; the row itself isn't clickable.
struct WorkspaceRow: View {
    let model: AppModel
    let workspace: Workspace
    let index: Int
    let showDetails: () -> Void

    private var id: UUID { workspace.id }
    private var isRestoring: Bool { model.restoringID == workspace.id }

    var body: some View {
        VStack(spacing: 10) {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                LayoutMapView(workspace)
                    .frame(width: 104, height: 64)
                description
            }
            .overlay(alignment: .topTrailing) {
                InfoButton(name: workspace.name, action: showDetails)
            }
            HStack(spacing: Theme.Space.s) {
                Button { model.restore(id, mode: .full) } label: {
                    WideLabel(title: isRestoring ? "Restoring…" : "Restore Everything")
                }
                .buttonStyle(.panelProminent)
                .help("Open this workspace’s apps and tabs, then move their windows into place")
                .accessibilityLabel("Restore everything, \(workspace.name)")

                Button { model.restore(id, mode: .layoutOnly) } label: {
                    WideLabel(title: "Move Windows Only")
                }
                .buttonStyle(.panelGlass)
                .help("Move the windows of apps that are already open, and leave closed apps closed")
                .accessibilityLabel("Move windows only, \(workspace.name)")
            }
            .disabled(model.isRestoring)
        }
        .padding(Theme.Space.s)
        .contentShape(Rectangle())
        .contextMenu {
            Button("Restore Everything") { model.restore(id, mode: .full) }
            Button("Move Windows Only") { model.restore(id, mode: .layoutOnly) }
            Button("Open Apps Only") { model.restore(id, mode: .appsOnly) }
            Divider()
            if index > 0 { Button("Move Up") { model.move(id, by: -1) } }
            if index < model.workspaces.count - 1 { Button("Move Down") { model.move(id, by: 1) } }
            Button("Options…", action: showDetails)
        }
    }

    private var description: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(workspace.name)
                .font(Theme.Text.heading)
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                // Clear of the options button.
                .padding(.trailing, 32)
            // The key goes under the summary when both don't fit on a line.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { summaryAndKey }
                VStack(alignment: .leading, spacing: 2) { summaryAndKey }
            }
            if let automation = workspace.automation {
                Text(automation)
                    .lineLimit(2)
            }
        }
        .font(Theme.Text.detail)
        .foregroundStyle(Theme.support)
        .padding(.top, Theme.Space.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var summaryAndKey: some View {
        Text(workspace.summary)
            .lineLimit(1)
        if let hotKey = HotKeyLabel.text(index) {
            KeyCap(hotKey)
                .help("Restores everything, from any app")
        }
    }
}

/// A keyboard shortcut, drawn as a key.
struct KeyCap: View {
    let keys: String

    init(_ keys: String) { self.keys = keys }

    var body: some View {
        Text(keys)
            .font(Theme.Text.detail)
            .foregroundStyle(Theme.support)
            .fixedSize()
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Theme.card)
                    .strokeBorder(Theme.cardEdge, lineWidth: 1)
            }
    }
}

private struct InfoButton: View {
    let name: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "info.circle")
                .font(.system(size: 16))
                .foregroundStyle(isHovering ? Color.primary : Theme.support)
                .frame(width: 28, height: 28)
                .background(.primary.opacity(isHovering ? 0.15 : 0), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("Options for “\(name)”")
        .accessibilityLabel("Options for \(name)")
    }
}

/// The hotkey of the workspace at a position in the list.
@MainActor
enum HotKeyLabel {
    static func text(_ index: Int) -> String? {
        HotKeyCenter.workspaceKeyCodes.indices.contains(index) ? "⌃⌘\(index + 1)" : nil
    }
}

extension Workspace {
    var summary: String {
        var parts = [Self.plural(includedApps.count, "app"), Self.plural(windowCount, "window")]
        if tabCount > 0 { parts.append(Self.plural(tabCount, "tab")) }
        return parts.joined(separator: ", ")
    }

    /// When it restores itself, or `nil` if it doesn't.
    var automation: String? {
        switch (restoreOnWake, restoreOnDisplayChange) {
        case (true, true): "Automatic after sleep and when displays connect"
        case (true, false): "Automatic after sleep"
        case (false, true): "Automatic when displays connect"
        case (false, false): nil
        }
    }

    static func plural(_ count: Int, _ noun: String) -> String {
        "\(count) \(noun)\(count == 1 ? "" : "s")"
    }
}

extension DisplayRule {
    /// "Studio Display + DELL U2723QE, MacBook open".
    var label: String {
        let names = monitors.isEmpty ? "No monitors chosen" : monitors.map(\.name).joined(separator: " + ")
        return switch lid {
        case .open: names + ", MacBook open"
        case .closed: names + ", MacBook closed"
        case .either, nil: names
        }
    }
}
