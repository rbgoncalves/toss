import Foundation
import ImageIO
import Vision

/// Finds photos that look nearly the same, such as a burst or a few takes of one shot, on this Mac:
/// Vision compares small versions of the pictures and nothing leaves the machine.
///
/// To stay fast and avoid false matches, only photos in the same folder taken within a few minutes
/// of each other are compared. The largest photo of each set is kept and the others are listed.
public enum SimilarPhotos {
    /// Vision's distance between two pictures below which they count as the same shot.
    /// Bursts measure about 0.07 to 0.12; different scenes 0.3 and up.
    static let threshold: Float = 0.15
    /// Takes of one shot are seconds or minutes apart.
    static let window: TimeInterval = 5 * 60
    static let minimumSize: Int64 = 50 * 1024

    /// A photo that may have lookalikes: where it is, when it was taken and how big it is.
    struct Candidate: Sendable {
        var url: URL
        var date: Date
        var pixels: Int
        var size: Int64
        /// Photos are only compared within one folder (or one library).
        var group: URL
        /// A favorite is kept over a bigger lookalike.
        var isFavorite = false
    }

    static func copies(among photos: [URL], context: ScanContext) async -> [FileItem] {
        let candidates = photos.map { url in
            let size = FS.fileSize(url)
            return Candidate(url: url, date: captureDate(url), pixels: pixels(url), size: size, group: url.deletingLastPathComponent())
        }
        return await copies(among: candidates, context: context) { featurePrint($0.url) }
    }

    /// The lookalikes to suggest, each pointing at the one that stays.
    static func copies(
        among candidates: [Candidate],
        context: ScanContext,
        print: (Candidate) async -> VNFeaturePrintObservation?
    ) async -> [FileItem] {
        var items: [FileItem] = []
        let byGroup = Dictionary(grouping: candidates.filter { $0.size >= minimumSize }, by: \.group)

        for (_, inGroup) in byGroup where inGroup.count > 1 {
            for burst in bursts(inGroup.sorted { $0.date < $1.date }) {
                var prints: [VNFeaturePrintObservation?] = []
                for candidate in burst { prints.append(await print(candidate)) }
                for set in similarSets(burst, prints: prints) {
                    let keeper = keeper(of: set, context: context)
                    for candidate in set where candidate.url != keeper.url {
                        items.append(FileItem(
                            url: candidate.url,
                            size: candidate.size,
                            detail: detail(keeper: keeper.url),
                            keptCopy: keeper.url
                        ))
                    }
                }
            }
        }
        return items.sorted { $0.size > $1.size }
    }

    public static func detail(keeper: URL) -> String {
        "Looks like \(keeper.lastPathComponent)"
    }

    /// Runs of photos where each was taken within the window of the previous one.
    static func bursts(_ sorted: [Candidate]) -> [[Candidate]] {
        var runs: [[Candidate]] = []
        var current: [Candidate] = []
        for candidate in sorted {
            if let last = current.last, candidate.date.timeIntervalSince(last.date) > window {
                if current.count > 1 { runs.append(current) }
                current = []
            }
            current.append(candidate)
        }
        if current.count > 1 { runs.append(current) }
        return runs
    }

    /// Splits a burst into sets of photos that look alike, joining any two that are close enough.
    static func similarSets(_ burst: [Candidate], prints: [VNFeaturePrintObservation?]) -> [[Candidate]] {
        var parent = Array(burst.indices)
        func root(_ i: Int) -> Int { parent[i] == i ? i : root(parent[i]) }

        for i in burst.indices {
            guard let a = prints[i] else { continue }
            for j in burst.indices where j > i {
                guard let b = prints[j] else { continue }
                var distance: Float = .infinity
                guard (try? a.computeDistance(&distance, to: b)) != nil, distance < threshold else { continue }
                parent[root(j)] = root(i)
            }
        }
        return Dictionary(grouping: burst.indices, by: root).values
            .filter { $0.count > 1 }
            .map { $0.map { burst[$0] } }
    }

    /// The photo to keep: the one the person picked, then a favorite, then the most pixels, then the biggest file.
    static func keeper(of set: [Candidate], context: ScanContext) -> Candidate {
        if let preferred = set.first(where: { context.preferredKeepers.contains($0.url.standardizedFileURL) }) {
            return preferred
        }
        return set.max { ($0.isFavorite ? 1 : 0, $0.pixels, $0.size) < ($1.isFavorite ? 1 : 0, $1.pixels, $1.size) }!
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
        smallImage(url).flatMap(featurePrint)
    }

    /// A version of the picture small enough to compare quickly.
    static func smallImage(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: printSize,
        ] as CFDictionary)
    }

    /// Longest side, in pixels, of the picture Vision looks at.
    public static let printSize = 512

    static func featurePrint(_ image: CGImage) -> VNFeaturePrintObservation? {
        let request = VNGenerateImageFeaturePrintRequest()
        try? VNImageRequestHandler(cgImage: image).perform([request])
        return request.results?.first
    }
}
