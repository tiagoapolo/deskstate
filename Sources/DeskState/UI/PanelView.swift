import SwiftUI

/// The home page and its pushed pages, shared by the menu bar and the standalone window.
struct PanelView: View {
    let model: AppModel
    var showsMenuBarTip = false

    enum Route: Hashable {
        case home
        case workspace(UUID)
        /// Save the current layout: as a new workspace (`nil`) or into an existing one.
        case capture(UUID?)
        /// Switch a saved workspace's apps on or off.
        case apps(UUID)
        /// Which monitors and lid state restore a workspace.
        case displays(UUID)
        case settings

        /// How deep the page sits in the navigation stack.
        var depth: Int {
            switch self {
            case .home: 0
            case .workspace, .settings, .capture(.none): 1
            case .capture(.some), .apps, .displays: 2
            }
        }
    }

    @State private var route: Route = .home
    /// Going deeper slides pages in from the right; going back, from the left.
    @State private var isForward = true
    @State private var pendingRoute: Route?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// What pages read and write. Writes go through `navigate(to:)` to pick the slide direction.
    private var navigation: Binding<Route> {
        Binding(get: { route }, set: { navigate(to: $0) })
    }

    var body: some View {
        ZStack(alignment: .top) {
            switch route {
            case .home:
                HomePage(model: model, route: navigation, showsMenuBarTip: showsMenuBarTip)
                    .transition(slide)
            case let .workspace(id):
                if let workspace = model.workspaces.first(where: { $0.id == id }) {
                    WorkspaceDetailPage(model: model, workspace: workspace, route: navigation)
                        .id(id)
                        .transition(slide)
                }
            case let .capture(id):
                CapturePage(model: model, existing: id.flatMap { id in model.workspaces.first { $0.id == id } }, route: navigation)
                    .transition(slide)
            case let .apps(id):
                if let workspace = model.workspaces.first(where: { $0.id == id }) {
                    EditAppsPage(model: model, workspace: workspace, route: navigation)
                        .transition(slide)
                }
            case let .displays(id):
                if let workspace = model.workspaces.first(where: { $0.id == id }) {
                    DisplayRulePage(model: model, workspace: workspace, route: navigation)
                        .transition(slide)
                }
            case .settings:
                SettingsPage(model: model, route: navigation)
                    .transition(slide)
            }
        }
        // One fixed size for every page. A menu bar window that resizes while pages slide
        // loses track of its content, which then lands off-centre and clipped.
        .frame(width: Theme.panelSize.width, height: Theme.panelSize.height, alignment: .top)
        .clipped()
        .onChange(of: pendingRoute) { _, next in
            // Runs after the pages have been redrawn with the new direction, so the page that
            // leaves slides the same way as the one that arrives.
            guard let next else { return }
            pendingRoute = nil
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .smooth(duration: 0.3)) { route = next }
        }
        .onChange(of: model.status) { _, status in
            if let status { AccessibilityNotification.Announcement(status.text).post() }
        }
        .onChange(of: model.workspaces.map(\.id)) { _, ids in
            // The workspace being viewed was deleted (from here or through a link).
            switch route {
            case let .workspace(id), let .capture(id?), let .apps(id), let .displays(id):
                if !ids.contains(id) { navigate(to: .home) }
            default:
                break
            }
        }
    }

    private var slide: AnyTransition {
        reduceMotion ? .opacity : .push(from: isForward ? .trailing : .leading)
    }

    /// A leaving page keeps the transition it had when last drawn, so the direction is set
    /// first and the page changes one update later, in `onChange(of: pendingRoute)`.
    private func navigate(to next: Route) {
        guard next != route else { return }
        isForward = next.depth >= route.depth
        pendingRoute = next
    }
}

// MARK: - Home

private struct HomePage: View {
    let model: AppModel
    @Binding var route: PanelView.Route
    let showsMenuBarTip: Bool

    private var isEmpty: Bool { model.workspaces.isEmpty }

    var body: some View {
        Page(model: model, scrolls: !isEmpty) {
            header
        } content: {
            VStack(spacing: Theme.Space.m) {
                notices
                if isEmpty {
                    EmptyState(model: model) { route = .capture(nil) }
                        .frame(maxHeight: .infinity)
                } else {
                    CardSection { rows }
                }
            }
        } footer: {
            if !isEmpty || model.canUndo { footer }
        }
        .animation(.smooth(duration: 0.25), value: model.canUndo)
        .animation(.smooth(duration: 0.25), value: model.isTrusted)
        .animation(.smooth(duration: 0.25), value: Updater.shared.pendingVersion)
    }

    private var header: some View {
        HStack {
            Text("DeskState")
                .font(Theme.Text.title)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            CircleButton(symbol: "gearshape", label: "Settings") { route = .settings }
        }
    }

    @ViewBuilder
    private var notices: some View {
        if showsMenuBarTip {
            Text("Click the desk icon in the menu bar to open DeskState. If the bar is full, you can always open DeskState from Finder.")
                .font(Theme.Text.support)
                .foregroundStyle(Theme.support)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.Space.xs)
        }

        if !model.isTrusted {
            Banner(symbol: "hand.raised.fill", symbolColor: Theme.warning,
                   title: "Allow Accessibility access", detail: "Needed to read and move windows.",
                   buttonTitle: "Allow") { model.requestAccessibility() }
                .transition(.opacity)
        } else if let version = Updater.shared.pendingVersion {
            Banner(symbol: "arrow.down.circle.fill",
                   title: "DeskState \(version) is available", detail: "Your workspaces stay as they are.",
                   buttonTitle: "Update") { Updater.shared.checkForUpdates() }
                .transition(.opacity)
        }
    }

    private var rows: some View {
        ForEach(Array(model.workspaces.enumerated()), id: \.element.id) { index, workspace in
            if index > 0 { RowDivider(inset: Theme.Space.s) }
            WorkspaceRow(model: model, workspace: workspace, index: index) {
                route = .workspace(workspace.id)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: Theme.Space.s) {
            if model.canUndo {
                Button { model.undoLastRestore() } label: {
                    WideLabel(title: "Undo Restore", symbol: "arrow.uturn.backward")
                }
                .fixedSize()
                .disabled(model.isRestoring)
                .help("Undo Last Restore")
                .transition(.opacity)
            }
            if !isEmpty {
                Button { route = .capture(nil) } label: {
                    WideLabel(title: "Save Current Layout", symbol: "plus")
                }
            }
        }
        .buttonStyle(.panelGlass)
        .controlSize(.large)
    }
}

/// Nothing saved yet: the displays connected now, waiting for a layout.
private struct EmptyState: View {
    let model: AppModel
    let save: () -> Void

    var body: some View {
        // Read so the drawing follows displays being plugged in.
        let _ = model.displayCount

        VStack(spacing: Theme.Space.s) {
            LayoutMapView(displays: Displays.current())
                .frame(height: 120)
                .padding(.horizontal, Theme.Space.l)
                .padding(.bottom, Theme.Space.s)
            Text("No saved layouts yet")
                .font(Theme.Text.heading)
            Text("Arrange your apps and windows the way you like, then click Save Current Layout.")
                .font(Theme.Text.support)
                .foregroundStyle(Theme.support)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Theme.Space.l)
            Button(action: save) {
                WideLabel(title: "Save Current Layout", symbol: "plus")
            }
            .buttonStyle(.panelProminent)
            .controlSize(.large)
            .padding(.top, Theme.Space.s)
        }
    }
}
