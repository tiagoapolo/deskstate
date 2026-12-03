import Foundation

/// Commands accepted through the `deskstate://` URL scheme.
///
///     deskstate://restore/Work                 restore the workspace named "Work"
///     deskstate://restore/Work?mode=layout     only move windows
///     deskstate://restore/Work?mode=apps       only launch apps
///     deskstate://restore/<uuid>               restore by id (survives renames)
///     deskstate://save/Work                    save (or replace) the current layout as "Work"
///     deskstate://undo                         undo the last restore
public enum URLCommand: Equatable, Sendable {
    case restore(target: String, mode: RestoreMode)
    case save(name: String)
    case undo

    public static let scheme = "deskstate"

    public init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = components.host?.lowercased()
        else { return nil }

        let argument = components.path
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .removingPercentEncoding ?? ""

        switch host {
        case "restore":
            guard !argument.isEmpty else { return nil }
            let mode: RestoreMode = switch components.queryItems?.first(where: { $0.name == "mode" })?.value {
            case "layout": .layoutOnly
            case "apps": .appsOnly
            default: .full
            }
            self = .restore(target: argument, mode: mode)
        case "save":
            guard !argument.isEmpty else { return nil }
            self = .save(name: argument)
        case "undo":
            self = .undo
        default:
            return nil
        }
    }

    public static func restoreLink(for workspace: Workspace) -> URL {
        URL(string: "\(scheme)://restore/\(workspace.id.uuidString)")!
    }
}
