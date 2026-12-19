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
        /// How much fine detail the photo has. Measured only for photos in a burst.
        var sharpness: Double = 0
    }

    static func copies(among photos: [URL], context: ScanContext) async -> [FileItem] {
        let candidates = photos.map { url in
            let size = FS.fileSize(url)
            return Candidate(url: url, date: captureDate(url), pixels: pixels(url), size: size, group: url.deletingLastPathComponent())
        }
        return await copies(among: candidates, context: context) { smallImage($0.url) }
    }

    /// The lookalikes to suggest, each pointing at the one that stays.
    static func copies(
        among candidates: [Candidate],
        context: ScanContext,
        image: (Candidate) async -> CGImage?
    ) async -> [FileItem] {
        var items: [FileItem] = []
        let byGroup = Dictionary(grouping: candidates.filter { $0.size >= minimumSize }, by: \.group)

        for (_, inGroup) in byGroup where inGroup.count > 1 {
            for burst in bursts(inGroup.sorted { $0.date < $1.date }) {
                var burst = burst
                var prints: [VNFeaturePrintObservation?] = []
                for index in burst.indices {
                    let picture = await image(burst[index])
                    prints.append(picture.flatMap(featurePrint))
                    burst[index].sharpness = picture.map(sharpness) ?? 0
                }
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

    /// The photo to keep: the one the person picked, then a favorite, then the sharpest, then the most
    /// pixels and the biggest file. Takes at least 70% as sharp as the sharpest count as equally sharp:
    /// grain and framing move the measure that much between good takes; a missed focus halves it.
    static func keeper(of set: [Candidate], context: ScanContext) -> Candidate {
        if let preferred = set.first(where: { context.preferredKeepers.contains($0.url.standardizedFileURL) }) {
            return preferred
        }
        let favorites = set.filter(\.isFavorite)
        let pool = favorites.isEmpty ? set : favorites
        let sharpest = pool.map(\.sharpness).max() ?? 0
        return pool.filter { $0.sharpness >= sharpest * 0.7 }.max { ($0.pixels, $0.size) < ($1.pixels, $1.size) }!
    }

    /// How much fine detail a picture has: the spread of its edges (the variance of the Laplacian),
    /// in its sharpest part. A portrait with a soft background is judged by the face, not the background.
    static func sharpness(_ image: CGImage) -> Double {
        let width = image.width, height = image.height
        guard width > 8, height > 8,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return 0 }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data else { return 0 }
        let pixels = data.assumingMemoryBound(to: UInt8.self)

        // A 4 × 4 grid of tiles; the sharpest tile speaks for the picture.
        let tiles = 4
        var best = 0.0
        for tileY in 0..<tiles {
            for tileX in 0..<tiles {
                let x0 = max(1, tileX * width / tiles), x1 = min(width - 1, (tileX + 1) * width / tiles)
                let y0 = max(1, tileY * height / tiles), y1 = min(height - 1, (tileY + 1) * height / tiles)
                var sum = 0.0, squares = 0.0, count = 0.0
                for y in y0..<y1 {
                    for x in x0..<x1 {
                        let i = y * width + x
                        let laplacian = Double(pixels[i - 1]) + Double(pixels[i + 1]) + Double(pixels[i - width])
                            + Double(pixels[i + width]) - 4 * Double(pixels[i])
                        sum += laplacian
                        squares += laplacian * laplacian
                        count += 1
                    }
                }
                guard count > 0 else { continue }
                let mean = sum / count
                best = max(best, squares / count - mean * mean)
            }
        }
        return best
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
