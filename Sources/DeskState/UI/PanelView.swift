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

    static let size = CGSize(width: 340, height: 500)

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
        .padding(12)
        // One fixed size for every page. A menu bar window that resizes while pages slide
        // loses track of its content, which then lands off-centre and clipped.
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .clipped()
        .onChange(of: pendingRoute) { _, next in
            // Runs after the pages have been redrawn with the new direction, so the page that
            // leaves slides the same way as the one that arrives.
            guard let next else { return }
            pendingRoute = nil
            withAnimation(.smooth(duration: 0.3)) { route = next }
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
        .push(from: isForward ? .trailing : .leading)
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

    var body: some View {
        VStack(spacing: 14) {
            header

            if showsMenuBarTip {
                Text("Click the desk icon in the menu bar to open DeskState. If the bar is full, you can always open DeskState from Finder.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !model.isTrusted {
                PermissionBanner(model: model)
            } else if let version = Updater.shared.pendingVersion {
                UpdateBanner(version: version)
            }

            saveArea

            if model.workspaces.isEmpty {
                EmptyState()
                    .frame(maxHeight: .infinity)
            } else {
                workspaceList
                    .frame(maxHeight: .infinity, alignment: .top)
            }

            if let status = model.status {
                StatusToast(status: status)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            if model.canUndo {
                Button {
                    model.undoLastRestore()
                } label: {
                    Label("Undo Last Restore", systemImage: "arrow.uturn.backward")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .disabled(model.isRestoring)
                .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.25), value: model.status)
        .animation(.smooth(duration: 0.25), value: model.canUndo)
        .animation(.smooth(duration: 0.25), value: model.isTrusted)
        .animation(.smooth(duration: 0.25), value: Updater.shared.pendingVersion)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 1) {
                Text("DeskState")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Text("Save and restore your window layouts")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                route = .settings
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 20, height: 20)
            }
            .glassButtonStyle()
            .buttonBorderShape(.circle)
            .help("Settings")
        }
    }

    // MARK: Save

    private var saveArea: some View {
        Button {
            route = .capture(nil)
        } label: {
            Label("Save Current Layout", systemImage: "plus")
                .font(.system(size: 13, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 3)
        }
        .glassButtonStyle(prominent: true)
        .controlSize(.large)
    }

    // MARK: List

    private var workspaceList: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("Workspaces")
            // Fills whatever height the page has left; scrolls only when the list is longer.
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    GlassSection { rows }
                    Text("▶ Restore everything  ·  ⧉ Move windows only")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .padding(.leading, 12)
                }
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var rows: some View {
        ForEach(Array(model.workspaces.enumerated()), id: \.element.id) { index, workspace in
            if index > 0 { RowDivider(inset: 50) }
            WorkspaceRow(model: model, workspace: workspace, index: index) {
                route = .workspace(workspace.id)
            }
        }
    }
}

// MARK: - Pieces

private struct PermissionBanner: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            IconTile(symbol: "hand.raised.fill", color: .orange, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("Allow Accessibility access")
                    .font(.system(size: 13, weight: .semibold))
                Text("Needed to read and move windows.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button("Allow") { model.requestAccessibility() }
                .glassButtonStyle(prominent: true)
                .tint(.orange)
        }
        .padding(10)
        .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous), tint: .orange.opacity(0.10))
    }
}

private struct UpdateBanner: View {
    let version: String

    var body: some View {
        HStack(spacing: 10) {
            IconTile(symbol: "arrow.down.circle.fill", color: .blue, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("DeskState \(version) is available")
                    .font(.system(size: 13, weight: .semibold))
                Text("Your workspaces stay as they are.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button("Update") { Updater.shared.checkForUpdates() }
                .glassButtonStyle(prominent: true)
        }
        .padding(10)
        .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous), tint: .blue.opacity(0.10))
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

private struct EmptyState: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "macwindow.on.rectangle")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)
            Text("No saved layouts yet")
                .font(.system(size: 13, weight: .semibold))
            Text("Arrange your apps and windows the way you like, then click Save Current Layout.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 20)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .glassSurface(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
