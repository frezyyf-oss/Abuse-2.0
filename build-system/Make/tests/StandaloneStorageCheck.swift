import Foundation

@main
enum StandaloneStorageCheck {
    static func main() throws {
        let manager = FileManager.default
        let support = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: support, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: support) }
        let sibling = support.appendingPathComponent("unrelated")
        try manager.createDirectory(at: sibling, withIntermediateDirectories: false)
        let root = { (path: String) in path + "/telegram-data" }
        let first = try StandaloneStorage.prepare(in: support, rootPath: root)
        precondition(first.deletingLastPathComponent().standardizedFileURL.path == support.standardizedFileURL.path)
        let marker = URL(fileURLWithPath: root(first.path)).appendingPathComponent("marker")
        let contents = Data("persist".utf8)
        try contents.write(to: marker)
        let second = try StandaloneStorage.prepare(in: support, rootPath: root)
        let restored = try Data(contentsOf: marker)
        precondition(first == second && restored == contents)
        precondition(manager.fileExists(atPath: sibling.path))
        do {
            _ = try StandaloneStorage.prepare(in: marker, rootPath: root)
            fatalError("A file cannot be used as the storage directory")
        } catch {
            // An inaccessible container must report a launch error.
        }
    }
}
