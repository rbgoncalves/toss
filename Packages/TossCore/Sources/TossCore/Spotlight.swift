import CoreServices
import Foundation

/// Reads metadata that only Spotlight keeps, such as when a file was last opened.
enum Spotlight {
    static func lastUsedDate(of url: URL) -> Date? {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) else { return nil }
        return MDItemCopyAttribute(item, "kMDItemLastUsedDate" as CFString) as? Date
    }

    static func isScreenCapture(_ url: URL) -> Bool {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) else { return false }
        return (MDItemCopyAttribute(item, "kMDItemIsScreenCapture" as CFString) as? Bool) == true
    }
}
