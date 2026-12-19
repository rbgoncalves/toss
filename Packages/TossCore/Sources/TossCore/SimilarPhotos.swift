import Foundation
import ImageIO
import Vision

/// Finds photos that look nearly the same, such as a burst or a few takes of one shot, on this Mac:
/// Vision compares small versions of the pictures and nothing leaves the machine.
///
/// To stay fast and avoid false matches, only photos in the same folder taken within a few minutes
/// of each other are compared. The largest photo of each set is kept and the others are listed.
enum SimilarPhotos {
    /// Vision's distance between two pictures below which they count as the same shot.
    /// Bursts measure about 0.07 to 0.12; different scenes 0.3 and up.
    static let threshold: Float = 0.15
    /// Takes of one shot are seconds or minutes apart.
    static let window: TimeInterval = 5 * 60
    static let minimumSize: Int64 = 50 * 1024

    static func copies(among photos: [URL], context: ScanContext) -> [FileItem] {
        var items: [FileItem] = []
        let byFolder = Dictionary(grouping: photos.filter { FS.fileSize($0) >= minimumSize }) { $0.deletingLastPathComponent() }

        for (_, inFolder) in byFolder where inFolder.count > 1 {
            let dated = inFolder.map { ($0, captureDate($0)) }.sorted { $0.1 < $1.1 }
            for burst in bursts(dated) {
                for set in similarSets(burst) {
                    let keeper = keeper(of: set, context: context)
                    for url in set where url != keeper {
                        items.append(FileItem(
                            url: url,
                            size: FS.allocatedSize(of: url),
                            detail: "Looks like \(keeper.lastPathComponent)",
                            keptCopy: keeper
                        ))
                    }
                }
            }
        }
        return items.sorted { $0.size > $1.size }
    }

    /// Runs of photos where each was taken within the window of the previous one.
    static func bursts(_ dated: [(URL, Date)]) -> [[URL]] {
        var runs: [[URL]] = []
        var current: [URL] = []
        var last: Date?
        for (url, date) in dated {
            if let last, date.timeIntervalSince(last) > window {
                if current.count > 1 { runs.append(current) }
                current = []
            }
            current.append(url)
            last = date
        }
        if current.count > 1 { runs.append(current) }
        return runs
    }

    /// Splits a burst into sets of photos that look alike, joining any two that are close enough.
    static func similarSets(_ urls: [URL]) -> [[URL]] {
        let prints = urls.map(featurePrint)
        var parent = Array(urls.indices)
        func root(_ i: Int) -> Int { parent[i] == i ? i : root(parent[i]) }

        for i in urls.indices {
            guard let a = prints[i] else { continue }
            for j in urls.indices where j > i {
                guard let b = prints[j] else { continue }
                var distance: Float = .infinity
                guard (try? a.computeDistance(&distance, to: b)) != nil, distance < threshold else { continue }
                parent[root(j)] = root(i)
            }
        }
        return Dictionary(grouping: urls.indices, by: root).values
            .filter { $0.count > 1 }
            .map { $0.map { urls[$0] } }
    }

    /// The photo to keep: the one the person picked, then the most pixels, then the biggest file.
    static func keeper(of urls: [URL], context: ScanContext) -> URL {
        if let preferred = urls.first(where: { context.preferredKeepers.contains($0.standardizedFileURL) }) {
            return preferred
        }
        return urls.max { (pixels($0), FS.fileSize($0)) < (pixels($1), FS.fileSize($1)) }!
    }

    /// When the photo was taken, from its metadata, or else when the file was last changed.
    static func captureDate(_ url: URL) -> Date {
        if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
           let text = exif[kCGImagePropertyExifDateTimeOriginal] as? String,
           let date = exifDate.date(from: text) {
            return date
        }
        return FS.modificationDate(url) ?? .distantPast
    }

    private static let exifDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter
    }()

    static func pixels(_ url: URL) -> Int {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return 0 }
        let width = properties[kCGImagePropertyPixelWidth] as? Int ?? 0
        let height = properties[kCGImagePropertyPixelHeight] as? Int ?? 0
        return width * height
    }

    /// Vision's fingerprint of a small version of the picture.
    static func featurePrint(_ url: URL) -> VNFeaturePrintObservation? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 512,
              ] as CFDictionary) else { return nil }
        let request = VNGenerateImageFeaturePrintRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return request.results?.first
    }
}
