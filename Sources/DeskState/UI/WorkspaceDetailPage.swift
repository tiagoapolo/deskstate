import DeskStateCore
import SwiftUI

/// Everything you can do with one workspace: its layout set big, the ways to restore it, then its
/// settings.
struct WorkspaceDetailPage: View {
    let model: AppModel
    let workspace: Workspace
    @Binding var route: PanelView.Route

    @State private var name: String
    @State private var isRenaming = false
    @State private var isConfirmingDelete = false
    @FocusState private var isNameFocused: Bool

    init(model: AppModel, workspace: Workspace, route: Binding<PanelView.Route>) {
        self.model = model
        self.workspace = workspace
        _route = route
        _name = State(initialValue: workspace.name)
    }

    private var id: UUID { workspace.id }
    private var index: Int? { model.workspaces.firstIndex { $0.id == id } }

    var body: some View {
        Page(model: model) {
            // Escape cancels renaming first, and only then goes back.
            NavBar(title: workspace.name, escapeGoesBack: !isRenaming) { open(.home) }
        } content: {
            VStack(spacing: Theme.Space.l) {
                layout
                restoreButtons
                contents
                automaticRestore
                automaticSave
                manage
            }
        }
        .animation(.smooth(duration: 0.25), value: isConfirmingDelete)
        .animation(.smooth(duration: 0.25), value: isRenaming)
    }

    /// Leaves the page, keeping a name that was being typed.
    private func open(_ next: PanelView.Route) {
        commitName()
        route = next
    }

    // MARK: Layout

    private var layout: some View {
        VStack(spacing: Theme.Space.s) {
            LayoutMapView(workspace)
                .frame(height: 128)
            HStack(spacing: Theme.Space.s) {
                Text(workspace.summary)
                if let hotKey = index.flatMap(HotKeyLabel.text) {
                    KeyCap(hotKey)
                        .help("Restores this workspace from any app")
                }
            }
            .font(Theme.Text.support)
            .foregroundStyle(Theme.support)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Restore

    private var restoreButtons: some View {
        VStack(spacing: Theme.Space.s) {
            Button { model.restore(id, mode: .full) } label: {
                WideLabel(title: model.restoringID == id ? "Restoring…" : "Restore Everything")
            }
            .buttonStyle(.panelProminent)
            .help("Open apps and tabs, then move windows")

            HStack(spacing: Theme.Space.s) {
                Button { model.restore(id, mode: .layoutOnly) } label: { WideLabel(title: "Move Windows Only") }
                    .help("Leave closed apps closed")
                Button { model.restore(id, mode: .appsOnly) } label: { WideLabel(title: "Open Apps Only") }
                    .help("Launch apps without moving windows")
            }
            .buttonStyle(.panelGlass)
        }
        .controlSize(.large)
        .disabled(model.isRestoring)
    }

    // MARK: What's in it

    private var contents: some View {
        CardSection {
            ActionRow(title: "Choose Apps", subtitle: appsSubtitle, symbol: "square.stack.3d.up", destination: .page) {
                HStack(spacing: 2) {
                    ForEach(workspace.includedApps.sortedForDisplay.prefix(4)) { AppIcon(app: $0, size: 18) }
                }
            } action: {
                open(.apps(id))
            }
            RowDivider()
            ActionRow(title: "Update with Current Layout", subtitle: "Capture what’s on screen now and choose apps",
                      symbol: "camera.viewfinder", destination: .page) { open(.capture(id)) }
        }
    }

    private var appsSubtitle: String {
        let included = workspace.includedApps.count
        let total = workspace.apps.count
        return included == total ? "All \(total) saved apps are restored" : "\(included) of \(total) saved apps are restored"
    }

    // MARK: Automatic

    private var automaticRestore: some View {
        CardSection(title: "Restore automatically") {
            ToggleRow(title: "After Waking from Sleep", symbol: "moon", isOn: Binding(
                get: { workspace.restoreOnWake },
                set: { model.setRestoreOnWake(id, $0) }
            ))
            RowDivider()
            ActionRow(title: "When Displays Connect", subtitle: displayRuleSubtitle,
                      symbol: "display.2", destination: .page) { open(.displays(id)) }
        }
    }

    private var displayRuleSubtitle: String {
        guard workspace.restoreOnDisplayChange else { return "Off" }
        return workspace.displayRule?.label ?? "The displays it was saved with"
    }

    private var automaticSave: some View {
        CardSection(title: "Save automatically") {
            ToggleRow(title: "Keep Up to Date", subtitle: keepUpToDateSubtitle,
                      symbol: "arrow.triangle.2.circlepath", isOn: Binding(
                          get: { workspace.isKeptUpToDate },
                          set: { model.setKeepUpToDate(id, $0) }
                      ))
            if let backup = model.autoUpdateBackups[id] {
                RowDivider()
                ActionRow(title: "Undo Last Automatic Save",
                          subtitle: "Saved \(backup.updatedAt.formatted(.relative(presentation: .named))), \(backup.reason.label)",
                          symbol: "arrow.uturn.backward") { model.undoAutoUpdate(id) }
            }
        }
    }

    private var keepUpToDateSubtitle: String {
        let moments = AppModel.AutoUpdateMoment.allCases.filter(model.autoUpdateMoments.contains).flatMap { moment in
            switch moment {
            case .displayDisconnected: ["display disconnect"]
            case .lockOrSleep: ["lock", "sleep"]
            case .logOut: ["log out"]
            }
        }
        guard let last = moments.last else { return "Turned off in Settings" }
        let list = moments.count == 1 ? last : moments.dropLast().joined(separator: ", ") + " and " + last
        return "Saves the layout on " + list
    }

    // MARK: Rename, link, delete

    private var manage: some View {
        CardSection {
            if isRenaming {
                nameField
            } else {
                ActionRow(title: "Rename", symbol: "pencil") {
                    name = workspace.name
                    isRenaming = true
                    isNameFocused = true
                }
            }
            RowDivider()
            ActionRow(title: "Copy Restore Link", subtitle: "For Raycast, Alfred, Shortcuts or Stream Deck",
                      symbol: "link") { model.copyRestoreLink(id) }
            RowDivider()
            if isConfirmingDelete {
                confirmDelete
            } else {
                ActionRow(title: "Delete Workspace", symbol: "trash", isDestructive: true) { isConfirmingDelete = true }
            }
        }
    }

    private var nameField: some View {
        HStack(spacing: 10) {
            RowSymbol(name: "pencil")
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .font(Theme.Text.row)
                .focused($isNameFocused)
                .onSubmit(commitName)
                .onExitCommand {
                    name = workspace.name
                    isRenaming = false
                }
            Button("Done", action: commitName)
                .buttonStyle(.panelGlass)
        }
        .padding(.horizontal, Theme.Space.s)
        .frame(minHeight: 44)
    }

    private func commitName() {
        guard isRenaming else { return }
        isRenaming = false
        if name.trimmingCharacters(in: .whitespacesAndNewlines) != workspace.name {
            model.rename(id, to: name)
        }
    }

    private var confirmDelete: some View {
        HStack(spacing: Theme.Space.s) {
            Text("Delete this workspace?")
                .font(Theme.Text.row)
            Spacer(minLength: 0)
            Button("Cancel") { isConfirmingDelete = false }
                .buttonStyle(.panelGlass)
            Button("Delete") { model.delete(id) }
                .buttonStyle(PanelButtonStyle(kind: .prominent(.red)))
        }
        .padding(.horizontal, Theme.Space.s)
        .frame(minHeight: 44)
        .transition(.opacity)
    }
}
