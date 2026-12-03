import AppKit
import DeskStateCore
import SwiftUI

/// One app with a switch: used when saving a workspace and when editing its apps.
struct AppToggleRow: View {
    let app: AppState
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Group {
                AppIcon(app: app)
                RowText(title: app.name, subtitle: detail)
            }
            .opacity(isOn ? 1 : 0.45)
            Spacer(minLength: 4)
            Toggle(app.name, isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture { isOn.toggle() }
        .animation(.easeOut(duration: 0.15), value: isOn)
    }

    private var detail: String {
        var parts: [String] = []
        parts.append(app.windows.isEmpty ? "No open windows" : Workspace.plural(app.windows.count, "window"))
        let tabs = (app.browserWindows ?? []).reduce(0) { $0 + $1.tabs.count }
        if tabs > 0 { parts.append(Workspace.plural(tabs, "tab")) }
        if app.isHidden { parts.append("hidden") }
        return parts.joined(separator: " · ")
    }
}

struct AppIcon: View {
    let app: AppState

    var body: some View {
        if let path = app.bundlePath, FileManager.default.fileExists(atPath: path) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
        } else {
            IconTile(symbol: "app.fill", color: .gray, size: 28)
        }
    }
}

extension Array where Element == AppState {
    /// Apps with windows first, then alphabetical.
    var sortedForDisplay: [AppState] {
        sorted { a, b in
            if a.windows.isEmpty != b.windows.isEmpty { return !a.windows.isEmpty }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }
}
