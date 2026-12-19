import Foundation

/// Paths the person chose to keep. They are left out of every later scan.
public struct IgnoreList: Codable, Sendable, Equatable {
    public private(set) var paths: Set<String>

    public init(paths: Set<String> = []) {
        self.paths = paths
    }

    public func contains(_ url: URL) -> Bool {
        paths.contains(Self.key(for: url))
    }

    public mutating func insert(_ urls: some Sequence<URL>) {
        paths.formUnion(urls.map(Self.key(for:)))
    }

    public mutating func remove(_ urls: some Sequence<URL>) {
        paths.subtract(urls.map(Self.key(for:)))
    }

    public mutating func removeAll() {
        paths.removeAll()
    }

    /// The finding without ignored items, or nil when nothing is left.
    func applied(to finding: Finding) -> Finding? {
        var finding = finding
        finding.items.removeAll { contains($0.url) }
        return finding.items.isEmpty ? nil : finding
    }

    private static func key(for url: URL) -> String {
        url.standardizedFileURL.path
    }

    // MARK: Persistence

    public static func load(from url: URL) -> IgnoreList {
        guard let data = try? Data(contentsOf: url) else { return IgnoreList() }
        return (try? JSONDecoder().decode(IgnoreList.self, from: data)) ?? IgnoreList()
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}
