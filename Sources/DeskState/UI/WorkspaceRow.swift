import DeskStateCore
import SwiftUI

/// One workspace on the home page. Click to restore; ⓘ opens its page.
struct WorkspaceRow: View {
    let model: AppModel
    let workspace: Workspace
    let index: Int
    let showDetails: () -> Void

    private var id: UUID { workspace.id }
    private var isRestoring: Bool { model.restoringID == workspace.id }

    var body: some View {
        HStack(spacing: 0) {
            Button {
                model.restore(id)
            } label: {
                HStack(spacing: 10) {
                    IconTile(symbol: workspace.symbol, color: workspace.color, size: 32)
                    RowText(title: workspace.name, subtitle: workspace.summary)
                    Spacer(minLength: 4)
                    trailing
                }
            }
            .buttonStyle(RowButtonStyle())
            .disabled(model.isRestoring && !isRestoring)
            .help("Restore “\(workspace.name)”")

            Button(action: showDetails) {
                Image(systemName: "info.circle")
                    .font(.system(size: 16))
                    .foregroundStyle(workspace.color)
                    .frame(width: 30, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Options for “\(workspace.name)”")
            .padding(.trailing, 2)
        }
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

    @ViewBuilder
    private var trailing: some View {
        if isRestoring {
            ProgressView().controlSize(.small)
        } else if index < 6 {
            Text("⌃⌘\(index + 1)")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
        }
    }
}

extension Workspace {
    var color: Color { Palette.color(for: id) }
    var symbol: String { displays.count > 1 ? "display.2" : "macwindow" }

    var summary: String {
        var parts = [Self.plural(includedApps.count, "app"), Self.plural(windowCount, "window")]
        if tabCount > 0 { parts.append(Self.plural(tabCount, "tab")) }
        if restoreOnWake || restoreOnDisplayChange { parts.append("auto") }
        return parts.joined(separator: " · ")
    }

    static func plural(_ count: Int, _ noun: String) -> String {
        "\(count) \(noun)\(count == 1 ? "" : "s")"
    }
}
