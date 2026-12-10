import Foundation

/// Reads and writes the library file. The format is shared, so the same file works on every
/// platform and two copies of it merge with the same rules.
public enum LibraryFile {
    /// The name of the library file inside its folder.
    public static let fileName = "library.json"

    public static func read(at url: URL) -> LibrarySnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(LibrarySnapshot.self, from: data)
    }

    @discardableResult
    public static func write(_ snapshot: LibrarySnapshot, to url: URL) -> Bool {
        guard let data = try? JSONEncoder().encode(snapshot) else { return false }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
