import Foundation

/// Reads and writes workspaces as JSON in one file.
public struct WorkspaceStore: Sendable {
    public let fileURL: URL

    /// `~/Library/Application Support/DeskState`
    public static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DeskState", isDirectory: true)
    }

    public init(directory: URL = WorkspaceStore.defaultDirectory) {
        fileURL = directory.appendingPathComponent("workspaces.json")
    }

    private struct File: Codable {
        var version: Int
        var workspaces: [Workspace]
    }

    private static let currentVersion = 1

    public func load() throws -> [Workspace] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(File.self, from: Data(contentsOf: fileURL)).workspaces
    }

    public func save(_ workspaces: [Workspace]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(File(version: Self.currentVersion, workspaces: workspaces))
        try data.write(to: fileURL, options: .atomic)
    }
}
