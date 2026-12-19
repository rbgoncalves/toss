import CoreServices
import Foundation

/// Tells when anything changes in a set of folders, through FSEvents: cheap, and the system
/// batches bursts of changes (a download, an unzip) into one call.
final class FolderWatcher {
    nonisolated(unsafe) private var stream: FSEventStreamRef?
    private let onChange: @MainActor () -> Void

    /// `onChange` runs on the main thread, at most every `latency` seconds.
    init(folders: [URL], latency: TimeInterval = 2, onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        let paths = folders.filter { FileManager.default.fileExists(atPath: $0.path) }.map(\.path) as CFArray
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            let watcher = Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.onChange() }
        }
        stream = FSEventStreamCreate(
            nil, callback, &context, paths, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer)
        )
        guard let stream else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
