import Foundation

/// Moves items to the Trash and back, and deletes what's already in the Trash when asked.
public enum Trasher {
    public struct TrashedItem: Hashable, Sendable {
        public var original: URL
        /// Where it ended up in the Trash, needed to put it back.
        public var trashed: URL?
    }

    public struct Failure: Hashable, Sendable {
        public var url: URL
        public var message: String
    }

    public struct Result: Sendable {
        public var trashed: [TrashedItem] = []
        public var failures: [Failure] = []
    }

    /// Moves items to the system Trash, or, with `trash`, into that folder instead (used by the demo home).
    public static func moveToTrash(_ urls: [URL], trash: URL? = nil) -> Result {
        var result = Result()
        for url in urls {
            do {
                let trashed: URL?
                if let trash {
                    try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
                    let destination = uniqueURL(for: url.lastPathComponent, in: trash)
                    try FileManager.default.moveItem(at: url, to: destination)
                    trashed = destination
                } else {
                    var resultingURL: NSURL?
                    try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
                    trashed = resultingURL as URL?
                }
                result.trashed.append(TrashedItem(original: url, trashed: trashed))
            } catch {
                result.failures.append(Failure(url: url, message: error.localizedDescription))
            }
        }
        return result
    }

    /// Deletes items for good. Only ever called on items that are already in the Trash,
    /// after the person confirmed. Returns the ones that could not be deleted.
    public static func deletePermanently(_ urls: [URL]) -> [Failure] {
        var failures: [Failure] = []
        for url in urls {
            do {
                try FileManager.default.removeItem(at: url)
            } catch {
                failures.append(Failure(url: url, message: error.localizedDescription))
            }
        }
        return failures
    }

    /// "name", or "name 2", "name 3"… when the Trash already holds something by that name, like Finder does.
    static func uniqueURL(for name: String, in folder: URL) -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var candidate = folder.appending(path: name)
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appending(path: ext.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(ext)")
            number += 1
        }
        return candidate
    }

    /// Puts items back where they were. Returns the ones that could not be restored.
    public static func restore(_ items: [TrashedItem]) -> [Failure] {
        var failures: [Failure] = []
        for item in items {
            guard let trashed = item.trashed else {
                failures.append(Failure(url: item.original, message: "Its place in the Trash is unknown."))
                continue
            }
            do {
                try FileManager.default.moveItem(at: trashed, to: item.original)
            } catch {
                failures.append(Failure(url: item.original, message: error.localizedDescription))
            }
        }
        return failures
    }
}
