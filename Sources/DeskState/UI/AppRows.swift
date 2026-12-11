import AppKit
import DeskStateCore
import SwiftUI

/// One app with a switch: used when saving a workspace and when editing its apps.
struct AppToggleRow: View {
    let app: AppState
    @Binding var isOn: Bool

    var body: some View {
        SwitchRow(title: app.name, subtitle: detail, isOn: $isOn, fadesWhenOff: true) {
            AppIcon(app: app, size: 26)
        }
    }

    private var detail: String {
        var parts: [String] = []
        parts.append(app.windows.isEmpty ? "No open windows" : Workspace.plural(app.windows.count, "window"))
        let tabs = (app.browserWindows ?? []).reduce(0) { $0 + $1.tabs.count }
        if tabs > 0 { parts.append(Workspace.plural(tabs, "tab")) }
        if app.isHidden { parts.append("hidden") }
        return parts.joined(separator: ", ")
    }
}

/// How many apps are switched on, and a button that switches them together.
struct AppListHeading: View {
    let text: String
    let button: String?
    let action: () -> Void

    var body: some View {
        HStack {
            Text(text)
                .font(Theme.Text.row)
                .foregroundStyle(Theme.support)
                .lineLimit(1)
                .monospacedDigit()
            Spacer(minLength: Theme.Space.s)
            if let button {
                Button(button, action: action)
                    .buttonStyle(.panelGlass)
                    .controlSize(.small)
                    .fixedSize()
            }
        }
        .frame(minHeight: 22)
        .padding(.leading, Theme.Space.m)
        .padding(.trailing, Theme.Space.xs)
        .padding(.bottom, -6)
    }
}

struct AppIcon: View {
    let app: AppState
    let size: CGFloat

    var body: some View {
        Group {
            if let path = app.bundlePath, FileManager.default.fileExists(atPath: path) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .interpolation(.high)
            } else {
                Image(systemName: "app.fill")
                    .resizable()
                    .foregroundStyle(.gray)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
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
