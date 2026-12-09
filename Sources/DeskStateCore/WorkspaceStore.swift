import Foundation

/// Reads and writes workspaces as JSON in one file, and the copies kept to undo automatic updates in another.
public struct WorkspaceStore: Sendable {
    public let fileURL: URL
    public let backupsURL: URL

    /// `~/Library/Application Support/DeskState`
    public static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DeskState", isDirectory: true)
    }

    public init(directory: URL = WorkspaceStore.defaultDirectory) {
        fileURL = directory.appendingPathComponent("workspaces.json")
        backupsURL = directory.appendingPathComponent("auto-update-backups.json")
    }

    private struct File: Codable {
        var version: Int
        var workspaces: [Workspace]
    }

    private static let currentVersion = 1

    private struct BackupsFile: Codable {
        var version: Int
        var backups: [AutoUpdateBackup]
    }

    public func load() throws -> [Workspace] {
        try read(File.self, from: fileURL)?.workspaces ?? []
    }

    public func save(_ workspaces: [Workspace]) throws {
        try write(File(version: Self.currentVersion, workspaces: workspaces), to: fileURL)
    }

    public func loadBackups() throws -> [AutoUpdateBackup] {
        try read(BackupsFile.self, from: backupsURL)?.backups ?? []
    }

    public func saveBackups(_ backups: [AutoUpdateBackup]) throws {
        try write(BackupsFile(version: Self.currentVersion, backups: backups), to: backupsURL)
    }

    private func read<T: Decodable>(_ type: T.Type, from url: URL) throws -> T? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: Data(contentsOf: url))
    }

    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: url, options: .atomic)
    }
}
