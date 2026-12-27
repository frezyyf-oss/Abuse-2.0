import Foundation

enum StandaloneStorage {
    // The app-group upgrader prunes unrelated directories. Never run it on Application Support.
    static func prepare(in support: URL, rootPath: (String) -> String) throws -> URL {
        var container = support.appendingPathComponent("TelegramStandalone", isDirectory: true)
        let root = URL(fileURLWithPath: rootPath(container.path), isDirectory: true)
        // BuildConfig writes the database key immediately, before the account manager starts.
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try container.setResourceValues(values)
        return container
    }
}
