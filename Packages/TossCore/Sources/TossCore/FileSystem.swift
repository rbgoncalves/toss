import Foundation

/// Small synchronous helpers over FileManager. Kept synchronous on purpose:
/// directory enumerators cannot be iterated from async contexts.
enum FS {
    static func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// Direct children, or none when the folder doesn't exist. Throws when macOS refuses access.
    static func childrenIfExists(of url: URL) throws -> [URL] {
        guard isDirectory(url) else { return [] }
        return try children(of: url)
    }

    /// Direct children, hidden ones included.
    static func children(of url: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey],
            options: []
        )
    }

    static func isSymbolicLink(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
    }

    static func isPackage(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) == true
    }

    static func modificationDate(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    /// When the file landed in its folder (for Downloads: when it was downloaded).
    static func dateAdded(_ url: URL) -> Date? {
        let values = try? url.resourceValues(forKeys: [.addedToDirectoryDateKey, .creationDateKey])
        return values?.addedToDirectoryDate ?? values?.creationDate
    }

    static func creationDate(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
    }

    /// The earliest date the file is known to have existed here: when it was added, created or last changed.
    static func firstSeen(_ url: URL) -> Date? {
        [dateAdded(url), creationDate(url), modificationDate(url)].compactMap { $0 }.min()
    }

    /// When the file was last opened. Spotlight also stamps files when they're created,
    /// so a date within a minute of the file's arrival doesn't count as an open.
    static func openedDate(_ url: URL) -> Date? {
        guard let used = Spotlight.lastUsedDate(of: url) else { return nil }
        if let arrived = firstSeen(url), used.timeIntervalSince(arrived) < 60 { return nil }
        return used
    }

    /// When the person last used the file: when it was last opened, or else when it arrived.
    static func lastActivity(_ url: URL) -> Date? {
        openedDate(url) ?? firstSeen(url)
    }

    /// Logical size in bytes (what Finder shows as the file's size).
    static func fileSize(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }

    /// Folders inside personal folders that hold app data or build output, never personal files.
    static let walkSkippedFolders: Set<String> = ["node_modules", "Library", "DerivedData", "Pods", "build", "dist"]

    /// Regular files under the roots, skipping hidden items, symlinks, bundles (apps, photo libraries) and build folders.
    /// Throws only when a root itself can't be read.
    static func walkFiles(in roots: [URL], maxDepth: Int = 6, limit: Int = 200_000) throws -> [URL] {
        var files: [URL] = []

        func walk(_ folder: URL, depth: Int, children: [URL]) {
            for child in children where files.count < limit {
                let name = child.lastPathComponent
                guard !name.hasPrefix("."), !isSymbolicLink(child) else { continue }
                if isDirectory(child) {
                    // A Photos library is read through Photos, never as files.
                    guard depth < maxDepth, !isPackage(child), !walkSkippedFolders.contains(name), child.pathExtension != "photoslibrary",
                          let grandchildren = try? Self.children(of: child)
                    else { continue }
                    walk(child, depth: depth + 1, children: grandchildren)
                } else {
                    files.append(child)
                }
            }
        }

        for root in roots {
            walk(root, depth: 1, children: try childrenIfExists(of: root))
        }
        return files
    }

    /// Allocated size on disk of a file, or of everything inside a folder.
    static func allocatedSize(of url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        func size(of file: URL) -> Int64 {
            guard let values = try? file.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else {
                return 0
            }
            return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }

        guard isDirectory(url) else { return size(of: url) }
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, _ in true }
        ) else { return 0 }

        var total: Int64 = 0
        for case let file as URL in enumerator {
            total += size(of: file)
        }
        return total
    }
}

public enum Describe {
    /// A span of time in words: "7 days", "a month", "3 months", "a year".
    public static func period(_ interval: TimeInterval) -> String {
        let days = max(Int((interval / 86_400).rounded()), 1)
        if days >= 365, days % 365 == 0 { return days == 365 ? "a year" : "\(days / 365) years" }
        if days >= 30, days % 30 == 0 { return days == 30 ? "a month" : "\(days / 30) months" }
        return days == 1 ? "a day" : "\(days) days"
    }

    static func relative(_ date: Date, to now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        // A date a moment ahead (clocks, or a scan started just before) reads "in 0 seconds" otherwise.
        if date > now || now.timeIntervalSince(date) < 60 { return "just now" }
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
