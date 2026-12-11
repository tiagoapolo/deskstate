import DeskStateCore
import SwiftUI

/// Switch a saved workspace's apps on or off. Changes save straight away, as in iOS Settings.
struct EditAppsPage: View {
    let model: AppModel
    let workspace: Workspace
    @Binding var route: PanelView.Route

    private var id: UUID { workspace.id }

    var body: some View {
        let apps = workspace.apps.sortedForDisplay
        let included = workspace.includedApps.count

        Page(model: model) {
            NavBar(title: "Choose Apps") { route = .workspace(id) }
        } content: {
            VStack(spacing: Theme.Space.m) {
                LayoutMapView(workspace)
                    .frame(height: 100)
                    .animation(.easeOut(duration: 0.15), value: included)

                AppListHeading(text: "\(included) of \(apps.count) apps in “\(workspace.name)”",
                               button: included < apps.count ? "Include All" : nil) { model.includeAllApps(in: id) }

                CardSection(footer: "Apps that are off stay saved but aren’t restored. To add an app that isn’t listed, open it and use Update with Current Layout.") {
                    ForEach(Array(apps.enumerated()), id: \.element.bundleID) { index, app in
                        if index > 0 { RowDivider(inset: 44) }
                        AppToggleRow(app: app, isOn: Binding(
                            get: { workspace.isIncluded(app.bundleID) },
                            set: { model.setApp(app.bundleID, included: $0, in: id) }
                        ))
                    }
                }
            }
        }
    }
}
