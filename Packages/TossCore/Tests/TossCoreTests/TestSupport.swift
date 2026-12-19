import Foundation
@testable import TossCore

/// A throwaway folder tree that looks like a home folder.
final class Sandbox {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appending(path: "TossTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    var downloads: URL { root.appending(path: "Downloads", directoryHint: .isDirectory) }
    var applications: URL { root.appending(path: "Applications", directoryHint: .isDirectory) }
    var projects: URL { root.appending(path: "Developer", directoryHint: .isDirectory) }

    @discardableResult
    func file(_ path: String, bytes: Int = 64, modified: Date? = nil) throws -> URL {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0, count: bytes).write(to: url)
        if let modified {
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
        }
        return url
    }

    @discardableResult
    func folder(_ path: String) throws -> URL {
        let url = root.appending(path: path, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func context(now: Date = .now) throws -> ScanContext {
        try folder("Downloads")
        return ScanContext(home: root, applicationFolders: [applications], projectRoots: [projects], now: now)
    }

    /// A file with random contents, so unrelated files never look like duplicates.
    @discardableResult
    func randomFile(_ path: String, bytes: Int, modified: Date? = nil) throws -> URL {
        let url = try file(path, bytes: 0)
        try Data((0..<bytes).map { _ in UInt8.random(in: 0...255) }).write(to: url)
        if let modified {
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
        }
        return url
    }

    func copy(_ from: String, to: String) throws {
        let target = root.appending(path: to)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: root.appending(path: from), to: target)
    }
}

extension Array where Element == Finding {
    func finding(_ id: String) -> Finding? { first { $0.id == id } }
}

extension Sandbox {
    /// A minimal app bundle with an Info.plist, in the sandbox's Applications folder.
    @discardableResult
    func app(_ name: String, id: String, bytes: Int = 4_000, appStore: Bool = false) throws -> URL {
        let app = applications.appending(path: "\(name).app", directoryHint: .isDirectory)
        let info: [String: Any] = ["CFBundleIdentifier": id, "CFBundleName": name]
        try file("Applications/\(name).app/Contents/MacOS/\(name)", bytes: bytes)
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: app.appending(path: "Contents/Info.plist"))
        if appStore { try file("Applications/\(name).app/Contents/_MASReceipt/receipt") }
        return app
    }
}
