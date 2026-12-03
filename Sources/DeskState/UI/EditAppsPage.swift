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

        VStack(spacing: 10) {
            NavBar(title: "Choose Apps") { route = .workspace(id) }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    SectionLabel("Apps in “\(workspace.name)” · \(included) of \(apps.count)")
                    if included < apps.count {
                        Button("Include All") { model.includeAllApps(in: id) }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.tint)
                            .fixedSize()
                            .padding(.trailing, 12)
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        GlassSection {
                            ForEach(Array(apps.enumerated()), id: \.element.bundleID) { index, app in
                                if index > 0 { RowDivider(inset: 46) }
                                AppToggleRow(app: app, isOn: Binding(
                                    get: { workspace.isIncluded(app.bundleID) },
                                    set: { model.setApp(app.bundleID, included: $0, in: id) }
                                ))
                            }
                        }
                        Text("Apps that are off stay saved but aren’t restored. To add an app that isn’t listed, open it and use Update with Current Layout.")
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 12)
                    }
                }
                .scrollIndicators(.never)
                .scrollBounceBehavior(.basedOnSize)
            }
            .frame(maxHeight: .infinity, alignment: .top)

            if let status = model.status {
                StatusToast(status: status)
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.25), value: model.status)
    }
}
