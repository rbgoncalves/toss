import Foundation

/// Moves items to the Trash and back. Sift never deletes anything itself.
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

    public static func moveToTrash(_ urls: [URL]) -> Result {
        var result = Result()
        for url in urls {
            do {
                var resultingURL: NSURL?
                try FileManager.default.trashItem(at: url, resultingItemURL: &resultingURL)
                result.trashed.append(TrashedItem(original: url, trashed: resultingURL as URL?))
            } catch {
                result.failures.append(Failure(url: url, message: error.localizedDescription))
            }
        }
        return result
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
