import DeskStateCore
import SwiftUI

/// Everything you can do with one workspace, laid out like an iOS Settings page.
struct WorkspaceDetailPage: View {
    let model: AppModel
    let workspace: Workspace
    @Binding var route: PanelView.Route

    @State private var name: String
    @State private var isConfirmingDelete = false

    init(model: AppModel, workspace: Workspace, route: Binding<PanelView.Route>) {
        self.model = model
        self.workspace = workspace
        _route = route
        _name = State(initialValue: workspace.name)
    }

    private var id: UUID { workspace.id }
    private var index: Int? { model.workspaces.firstIndex { $0.id == id } }

    var body: some View {
        VStack(spacing: 10) {
            NavBar(title: workspace.name) { commitName(); route = .home }

            ScrollView {
                content
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
        }
        .animation(.smooth(duration: 0.25), value: isConfirmingDelete)
        .animation(.smooth(duration: 0.25), value: model.status)
    }

    private var content: some View {
        VStack(spacing: 14) {
            hero

            VStack(alignment: .leading, spacing: 6) {
                SectionLabel("Restore")
                GlassSection {
                    ActionRow(title: "Restore Everything", subtitle: "Open apps and tabs, then move windows",
                              symbol: "play.fill", color: workspace.color) { model.restore(id, mode: .full) }
                    RowDivider()
                    ActionRow(title: "Move Windows Only", subtitle: "Leave closed apps closed",
                              symbol: "rectangle.on.rectangle", color: .blue) { model.restore(id, mode: .layoutOnly) }
                    RowDivider()
                    ActionRow(title: "Open Apps Only", subtitle: "Launch apps without moving windows",
                              symbol: "square.grid.2x2.fill", color: .purple) { model.restore(id, mode: .appsOnly) }
                }
                .disabled(model.isRestoring)
            }

            VStack(alignment: .leading, spacing: 6) {
                SectionLabel("Restore Automatically")
                GlassSection {
                    ToggleRow(title: "After Waking from Sleep", symbol: "moon.fill", color: .indigo, isOn: Binding(
                        get: { workspace.restoreOnWake },
                        set: { model.setRestoreOnWake(id, $0) }
                    ))
                    RowDivider()
                    ActionRow(title: "When Displays Connect", subtitle: displayRuleSubtitle,
                              symbol: "display.2", color: .teal, showsChevron: true) {
                        commitName()
                        route = .displays(id)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                SectionLabel("Save Automatically")
                GlassSection {
                    ToggleRow(title: "Keep Up to Date", subtitle: keepUpToDateSubtitle,
                              symbol: "arrow.triangle.2.circlepath", color: .mint, isOn: Binding(
                                  get: { workspace.isKeptUpToDate },
                                  set: { model.setKeepUpToDate(id, $0) }
                              ))
                    if let backup = model.autoUpdateBackups[id] {
                        RowDivider()
                        ActionRow(title: "Undo Last Update",
                                  subtitle: "Updated \(backup.updatedAt.formatted(.relative(presentation: .named))) · \(backup.reason.label)",
                                  symbol: "arrow.uturn.backward", color: .gray) { model.undoAutoUpdate(id) }
                    }
                }
            }

            GlassSection {
                ActionRow(title: "Choose Apps", subtitle: appsSubtitle,
                          symbol: "square.stack.3d.up.fill", color: .pink, showsChevron: true) {
                    commitName()
                    route = .apps(id)
                }
                RowDivider()
                ActionRow(title: "Update with Current Layout", subtitle: "Capture what’s on screen now and choose apps",
                          symbol: "camera.viewfinder", color: .orange, showsChevron: true) {
                    commitName()
                    route = .capture(id)
                }
                RowDivider()
                ActionRow(title: "Copy Restore Link", subtitle: "For Raycast, Alfred, Shortcuts or Stream Deck",
                          symbol: "link", color: .gray) { model.copyRestoreLink(id) }
            }

            if let status = model.status {
                StatusToast(status: status)
                    .transition(.opacity)
            }

            deleteArea
        }
        .padding(.bottom, 4)
    }

    // MARK: Hero

    private var hero: some View {
        VStack(spacing: 6) {
            IconTile(symbol: workspace.symbol, color: workspace.color, size: 46)
            TextField("Name", text: $name)
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .semibold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 220)
                .onSubmit(commitName)
                .help("Click to rename")
            Text(heroSubtitle)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }

    private var heroSubtitle: String {
        var parts = [workspace.summary.replacingOccurrences(of: " · auto", with: "")]
        if let index, index < 6 { parts.append("⌃⌘\(index + 1)") }
        return parts.joined(separator: " · ")
    }

    private var appsSubtitle: String {
        let included = workspace.includedApps.count
        let total = workspace.apps.count
        return included == total ? "All \(total) saved apps are restored" : "\(included) of \(total) saved apps are restored"
    }

    private var displayRuleSubtitle: String {
        guard workspace.restoreOnDisplayChange else { return "Off" }
        return workspace.displayRule?.summary ?? "The displays it was saved with"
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

    private func commitName() {
        if name.trimmingCharacters(in: .whitespacesAndNewlines) != workspace.name {
            model.rename(id, to: name)
        }
    }

    // MARK: Delete

    @ViewBuilder
    private var deleteArea: some View {
        if isConfirmingDelete {
            HStack(spacing: 8) {
                Text("Delete this workspace?")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Button("Cancel") { isConfirmingDelete = false }
                    .glassButtonStyle()
                Button("Delete") { model.delete(id) }
                    .glassButtonStyle(prominent: true)
                    .tint(.red)
            }
            .padding(.horizontal, 4)
            .transition(.opacity)
        } else {
            Button(role: .destructive) {
                isConfirmingDelete = true
            } label: {
                Text("Delete Workspace")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 4)
            .transition(.opacity)
        }
    }
}
