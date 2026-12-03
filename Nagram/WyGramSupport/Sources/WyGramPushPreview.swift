import Foundation

public struct WyGramPushPreviewSettings: Codable, Equatable {
    public let displayNames: Bool
    public let displayPreviews: Bool

    public init(displayNames: Bool, displayPreviews: Bool) {
        self.displayNames = displayNames
        self.displayPreviews = displayPreviews
    }
}

extension WyGramPushBridge {
    static func writeProtectedData(_ data: Data, name: String, directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let file = directory.appendingPathComponent(name)
        try data.write(to: file, options: .atomic)
        var attributes: [FileAttributeKey: Any] = [.posixPermissions: 0o600]
        #if os(iOS)
        attributes[.protectionKey] = FileProtectionType.completeUntilFirstUserAuthentication
        #endif
        try FileManager.default.setAttributes(attributes, ofItemAtPath: file.path)
    }

    private static func protectedData(name: String, directory: URL) -> Data? {
        let file = directory.appendingPathComponent(name)
        guard let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
              values.isRegularFile == true, values.isSymbolicLink != true,
              let size = values.fileSize, size > 0, size < 8192,
              let data = try? Data(contentsOf: file), data.count < 8192 else {
            return nil
        }
        return data
    }

    public static func writePreviewSettings(_ settings: WyGramPushPreviewSettings, directory: URL) throws {
        try self.writeProtectedData(JSONEncoder().encode(settings), name: "preview-settings.json", directory: directory)
    }

    public static func previewSettings(directory: URL) -> WyGramPushPreviewSettings? {
        guard let data = self.protectedData(name: "preview-settings.json", directory: directory) else { return nil }
        return try? JSONDecoder().decode(WyGramPushPreviewSettings.self, from: data)
    }

    public static func writeLockState(_ data: Data, directory: URL) throws {
        guard !data.isEmpty, data.count < 8192 else { throw CocoaError(.fileWriteInvalidFileName) }
        try self.writeProtectedData(data, name: "lock-state.json", directory: directory)
    }

    public static func lockStateData(directory: URL) -> Data? {
        return self.protectedData(name: "lock-state.json", directory: directory)
    }
}
