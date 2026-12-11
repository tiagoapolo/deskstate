import AppKit
import DeskStateCore
import SwiftUI

/// Name a workspace and choose which of the running apps belong in it, then save.
/// Used both for new workspaces and for updating an existing one with the current layout.
struct CapturePage: View {
    let model: AppModel
    /// The workspace being updated, or `nil` for a new one.
    let existing: Workspace?
    @Binding var route: PanelView.Route

    @State private var captured: Workspace?
    @State private var name: String
    @State private var excluded: Set<String>
    @State private var restoreOnDisplayChange: Bool
    @State private var saveTabs: Bool

    /// The last choice on this page, used for new workspaces.
    init(model: AppModel, existing: Workspace?, route: Binding<PanelView.Route>) {
        self.model = model
        self.existing = existing
        _route = route
        _name = State(initialValue: existing?.name ?? model.suggestedName)
        _excluded = State(initialValue: existing?.excludedBundleIDs ?? [])
        _restoreOnDisplayChange = State(initialValue: existing?.restoreOnDisplayChange ?? false)
        _saveTabs = State(initialValue: BrowserBridge.savesTabs(existing))
    }

    var body: some View {
        Page(model: model, scrolls: captured != nil && model.isTrusted) {
            NavBar(title: existing == nil ? "New Workspace" : "Update Workspace", back: goBack)
        } content: {
            if !model.isTrusted {
                permissionNeeded
            } else if let captured {
                form(saveTabs ? captured : captured.withoutTabs(), captured: captured)
            } else {
                loading
            }
        } footer: {
            footer
        }
        .animation(.smooth(duration: 0.25), value: captured == nil)
        .task { await captureIfNeeded() }
        .onChange(of: model.isTrusted) { _, _ in
            Task { await captureIfNeeded() }
        }
    }

    private func captureIfNeeded() async {
        guard captured == nil, model.isTrusted else { return }
        // Let the page finish sliding in; reading tabs over AppleScript can take a moment.
        try? await Task.sleep(for: .milliseconds(350))
        captured = model.captureCurrentLayout()
    }

    // MARK: Form

    /// `workspace` is what would be saved; `captured` also has the tabs when they are left out.
    private func form(_ workspace: Workspace, captured: Workspace) -> some View {
        VStack(spacing: Theme.Space.m) {
            LayoutMapView(workspace.excluding(excluded))
                .frame(height: 100)
                .animation(.easeOut(duration: 0.15), value: excluded)
            nameField
            options(captured)
            appList(workspace)
        }
    }

    private var loading: some View {
        VStack(spacing: Theme.Space.l) {
            LayoutMapView(displays: Displays.current())
                .frame(height: 100)
                .opacity(0.5)
            ProgressView("Reading your windows…")
                .controlSize(.small)
                .font(Theme.Text.support)
                .foregroundStyle(Theme.support)
        }
    }

    private var permissionNeeded: some View {
        VStack(spacing: Theme.Space.m) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 30))
                .foregroundStyle(Theme.warning)
                .accessibilityHidden(true)
            Text("DeskState needs Accessibility access to see your windows.")
                .font(Theme.Text.support)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.support)
            Button("Allow Access") { model.requestAccessibility() }
                .buttonStyle(.panelProminent)
                .controlSize(.large)
        }
        .padding(.horizontal, Theme.Space.xl)
    }

    // MARK: Name

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var nameField: some View {
        TextField("Name", text: $name, prompt: Text("Name this workspace, e.g. Work"))
            .textFieldStyle(.plain)
            .font(Theme.Text.heading)
            .padding(.horizontal, Theme.Space.m)
            .frame(minHeight: 38)
            .card()
            .onSubmit(save)
    }

    // MARK: Options

    @ViewBuilder
    private func options(_ captured: Workspace) -> some View {
        let showsDisplays = captured.hasExternalDisplay
        let showsTabs = captured.tabCount > 0
        if showsDisplays || showsTabs {
            let rule = model.suggestedDisplayRule(for: captured, existing: existing)
            let owner = restoreOnDisplayChange && showsDisplays ? model.displayTriggerOwner(for: rule, excluding: existing?.id) : nil
            CardSection(footer: owner.map { "“\($0.name)” has the same display rule. Saving turns it off there." }) {
                if showsDisplays {
                    displayTrigger(rule)
                    if showsTabs { RowDivider() }
                }
                if showsTabs { tabsToggle(captured) }
            }
        }
    }

    /// Offered when an external monitor is connected: restore this layout whenever these monitors
    /// connect again with the lid as it is now. The rule can be changed later on the workspace's page.
    private func displayTrigger(_ rule: DisplayRule) -> some View {
        ToggleRow(title: "Restore When These Displays Connect", subtitle: rule.label,
                  symbol: "display.2", isOn: $restoreOnDisplayChange)
    }

    /// Offered when a browser's tabs were read: save them so a restore reopens the pages,
    /// or leave them out and only bring the browser's windows back.
    private func tabsToggle(_ captured: Workspace) -> some View {
        let browsers = captured.apps
            .filter { !excluded.contains($0.bundleID) && !($0.browserWindows ?? []).isEmpty }
            .map(\.name)
        let tabs = captured.excluding(excluded).tabCount
        return ToggleRow(
            title: "Save Browser Tabs",
            subtitle: saveTabs
                ? "\(Workspace.plural(tabs, "tab")) in \(browsers.joined(separator: ", "))"
                : "Restores browser windows without reopening pages",
            symbol: "globe",
            isOn: $saveTabs
        )
        .disabled(browsers.isEmpty)
    }

    // MARK: Apps

    private var selectedCount: Int {
        captured?.apps.filter { !excluded.contains($0.bundleID) }.count ?? 0
    }

    @ViewBuilder
    private func appList(_ workspace: Workspace) -> some View {
        let apps = workspace.apps.sortedForDisplay
        if apps.isEmpty {
            Text("No apps are open right now.")
                .font(Theme.Text.support)
                .foregroundStyle(Theme.support)
                .padding(.vertical, Theme.Space.l)
        } else {
            AppListHeading(text: "\(selectedCount) of \(apps.count) apps included",
                           button: selectedCount == apps.count ? "Select None" : "Select All") {
                let ids = Set(apps.map(\.bundleID))
                if selectedCount == apps.count {
                    excluded.formUnion(ids)
                } else {
                    excluded.subtract(ids)
                }
            }
            CardSection {
                ForEach(Array(apps.enumerated()), id: \.element.bundleID) { index, app in
                    if index > 0 { RowDivider(inset: 44) }
                    AppToggleRow(app: app, isOn: Binding(
                        get: { !excluded.contains(app.bundleID) },
                        set: { isOn in
                            if isOn { excluded.remove(app.bundleID) } else { excluded.insert(app.bundleID) }
                        }
                    ))
                }
            }
        }
    }

    // MARK: Save

    /// Another workspace already uses the typed name.
    private var nameTakenBy: Workspace? {
        guard let other = model.workspace(named: trimmedName), other.id != existing?.id else { return nil }
        return other
    }

    private var canSave: Bool {
        captured != nil && !trimmedName.isEmpty && selectedCount > 0 && !(existing != nil && nameTakenBy != nil)
    }

    private var footer: some View {
        VStack(spacing: Theme.Space.s) {
            if let other = nameTakenBy {
                notice(existing == nil
                       ? "This replaces the saved “\(other.name)”."
                       : "Another workspace is already named “\(other.name)”.",
                       color: existing == nil ? Theme.warning : Theme.danger)
            } else if captured != nil, selectedCount == 0 {
                notice("Turn on at least one app.", color: Theme.support)
            }

            Button(action: save) {
                WideLabel(title: existing == nil ? "Save Workspace" : "Update Workspace")
            }
            .buttonStyle(.panelProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(!canSave)
        }
    }

    private func notice(_ text: String, color: Color) -> some View {
        Text(text)
            .font(Theme.Text.support)
            .foregroundStyle(color)
    }

    private func save() {
        guard canSave, let captured,
              let id = model.save(
                  saveTabs ? captured : captured.withoutTabs(), named: trimmedName, excluding: excluded, replacing: existing?.id,
                  // Without an external monitor the switch isn't shown; keep whatever was set.
                  restoreOnDisplayChange: captured.hasExternalDisplay ? restoreOnDisplayChange : nil
              )
        else { return }
        UserDefaults.standard.set(saveTabs, forKey: BrowserBridge.saveTabsDefaultsKey)
        route = existing == nil ? .home : .workspace(id)
    }

    private func goBack() {
        route = existing.map { .workspace($0.id) } ?? .home
    }
}
