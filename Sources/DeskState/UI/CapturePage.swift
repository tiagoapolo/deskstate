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
    private static let saveTabsKey = "saveBrowserTabs"

    init(model: AppModel, existing: Workspace?, route: Binding<PanelView.Route>) {
        self.model = model
        self.existing = existing
        _route = route
        _name = State(initialValue: existing?.name ?? model.suggestedName)
        _excluded = State(initialValue: existing?.excludedBundleIDs ?? [])
        _restoreOnDisplayChange = State(initialValue: existing?.restoreOnDisplayChange ?? false)
        // An update keeps what the workspace did last time it had a browser; otherwise the last choice.
        let savedBrowser = existing?.apps.first { BrowserBridge.isSupported($0.bundleID) }
        _saveTabs = State(initialValue: savedBrowser.map { $0.browserWindows != nil }
            ?? (UserDefaults.standard.object(forKey: Self.saveTabsKey) as? Bool ?? true))
    }

    var body: some View {
        VStack(spacing: 12) {
            NavBar(title: existing == nil ? "New Workspace" : "Update Workspace", back: goBack)

            nameField

            if let captured, captured.hasExternalDisplay {
                displayTrigger(captured)
                    .transition(.opacity)
            }

            if let captured, captured.tabCount > 0 {
                tabsToggle(captured)
                    .transition(.opacity)
            }

            Group {
                if !model.isTrusted {
                    permissionNeeded
                } else if let captured {
                    appList(saveTabs ? captured : captured.withoutTabs())
                } else {
                    ProgressView("Reading your windows…")
                        .controlSize(.small)
                        .font(.system(size: 11))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)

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

    // MARK: Display trigger

    /// Offered when an external monitor is connected: restore this layout whenever these monitors
    /// connect again with the lid as it is now. The rule can be changed later on the workspace's page.
    private func displayTrigger(_ captured: Workspace) -> some View {
        let rule = model.suggestedDisplayRule(for: captured, existing: existing)
        let owner = model.displayTriggerOwner(for: rule, excluding: existing?.id)
        return VStack(alignment: .leading, spacing: 4) {
            GlassSection {
                ToggleRow(
                    title: "Restore When These Displays Connect",
                    subtitle: rule.summary,
                    symbol: "display.2",
                    color: .teal,
                    isOn: $restoreOnDisplayChange
                )
            }
            if restoreOnDisplayChange, let owner {
                Text("“\(owner.name)” has the same display rule. Saving turns it off there.")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }
        }
    }

    // MARK: Tabs

    /// Offered when a browser's tabs were read: save them so a restore reopens the pages,
    /// or leave them out and only bring the browser's windows back.
    private func tabsToggle(_ captured: Workspace) -> some View {
        let browsers = captured.apps
            .filter { !excluded.contains($0.bundleID) && !($0.browserWindows ?? []).isEmpty }
            .map(\.name)
        let tabs = captured.excluding(excluded).tabCount
        return GlassSection {
            ToggleRow(
                title: "Save Browser Tabs",
                subtitle: saveTabs
                    ? "\(Workspace.plural(tabs, "tab")) in \(browsers.joined(separator: ", "))"
                    : "Restores browser windows without reopening pages",
                symbol: "globe",
                color: .blue,
                isOn: $saveTabs
            )
        }
        .disabled(browsers.isEmpty)
        .opacity(browsers.isEmpty ? 0.5 : 1)
    }

    // MARK: Name

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var nameField: some View {
        TextField("Name", text: $name, prompt: Text("Name this workspace, e.g. Work"))
            .textFieldStyle(.plain)
            .font(.system(size: 14))
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .glassSurface(in: Capsule())
            .onSubmit(save)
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
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    SectionLabel("Apps to include · \(selectedCount) of \(apps.count)")
                    Button(selectedCount == apps.count ? "Select None" : "Select All") {
                        let ids = Set(apps.map(\.bundleID))
                        if selectedCount == apps.count {
                            excluded.formUnion(ids)
                        } else {
                            excluded.subtract(ids)
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.tint)
                    .fixedSize()
                    .padding(.trailing, 12)
                }

                ScrollView {
                    GlassSection {
                        ForEach(Array(apps.enumerated()), id: \.element.bundleID) { index, app in
                            if index > 0 { RowDivider(inset: 46) }
                            AppToggleRow(app: app, isOn: Binding(
                                get: { !excluded.contains(app.bundleID) },
                                set: { isOn in
                                    if isOn { excluded.remove(app.bundleID) } else { excluded.insert(app.bundleID) }
                                }
                            ))
                        }
                    }
                }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    private var permissionNeeded: some View {
        VStack(spacing: 10) {
            IconTile(symbol: "hand.raised.fill", color: .orange, size: 40)
            Text("DeskState needs Accessibility access to see your windows.")
                .font(.system(size: 12))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("Allow Access") { model.requestAccessibility() }
                .glassButtonStyle(prominent: true)
                .tint(.orange)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        VStack(spacing: 6) {
            if let other = nameTakenBy {
                Text(existing == nil
                     ? "This replaces the saved “\(other.name)”."
                     : "Another workspace is already named “\(other.name)”.")
                    .font(.system(size: 11))
                    .foregroundStyle(existing == nil ? .orange : .red)
            } else if captured != nil, selectedCount == 0 {
                Text("Turn on at least one app.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Button(action: save) {
                Text(existing == nil ? "Save Workspace" : "Update Workspace")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 3)
            }
            .glassButtonStyle(prominent: true)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(!canSave)
        }
    }

    private func save() {
        guard canSave, let captured,
              let id = model.save(
                  saveTabs ? captured : captured.withoutTabs(), named: trimmedName, excluding: excluded, replacing: existing?.id,
                  // Without an external monitor the switch isn't shown; keep whatever was set.
                  restoreOnDisplayChange: captured.hasExternalDisplay ? restoreOnDisplayChange : nil
              )
        else { return }
        UserDefaults.standard.set(saveTabs, forKey: Self.saveTabsKey)
        route = existing == nil ? .home : .workspace(id)
    }

    private func goBack() {
        route = existing.map { .workspace($0.id) } ?? .home
    }
}
