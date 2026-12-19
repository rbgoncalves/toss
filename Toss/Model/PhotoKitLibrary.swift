import AppKit
import AVFoundation
import Photos
import TossCore

/// The Photos library, read through PhotoKit. Toss never touches the library's files: it asks Photos,
/// and removing goes through Photos too, which confirms first and keeps items in Recently Deleted.
nonisolated struct PhotoKitLibrary: PhotoLibrary {
    // MARK: Access

    static var status: PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .readWrite) }
    static var isAuthorized: Bool { status == .authorized || status == .limited }
    static var isDenied: Bool { status == .denied || status == .restricted }

    /// Shows the system prompt the first time. True when Toss may look.
    static func requestAccess() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return status == .authorized || status == .limited
    }

    // MARK: Reading

    func assets() async throws -> [LibraryAsset] {
        let options = PHFetchOptions()
        options.includeAssetSourceTypes = [.typeUserLibrary]
        let result = PHAsset.fetchAssets(with: options)
        var assets: [LibraryAsset] = []
        assets.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            let kind: LibraryAsset.Kind
            switch asset.mediaType {
            case .image: kind = asset.mediaSubtypes.contains(.photoScreenshot) ? .screenshot : .photo
            case .video: kind = .video
            default: return
            }
            assets.append(LibraryAsset(
                url: URL(libraryAsset: asset.localIdentifier),
                kind: kind,
                created: asset.creationDate ?? .distantPast,
                pixels: asset.pixelWidth * asset.pixelHeight,
                isFavorite: asset.isFavorite
            ))
        }
        return assets
    }

    func file(of asset: LibraryAsset) async -> (name: String, size: Int64) {
        guard let phAsset = Self.asset(at: asset.url) else { return ("Photo", 0) }
        let resources = PHAssetResource.assetResources(for: phAsset)
        let original = resources.first { [.photo, .video, .fullSizePhoto, .fullSizeVideo].contains($0.type) } ?? resources.first
        // PhotoKit has no public size. "fileSize" is the key Photos keeps it under; every resource counts,
        // since a Live Photo's video and edited versions go too.
        let size = resources.reduce(Int64(0)) { $0 + ((($1.value(forKey: "fileSize") as? NSNumber)?.int64Value) ?? 0) }
        return (original?.originalFilename ?? "Photo", size)
    }

    func image(of asset: LibraryAsset, maxPixelSize: Int) async -> CGImage? {
        await Self.image(at: asset.url, maxPixelSize: maxPixelSize, downloading: false)
    }

    /// A picture of the asset, at most this big. Without `downloading`, only what's on this Mac.
    static func image(at url: URL, maxPixelSize: Int, downloading: Bool) async -> CGImage? {
        guard let asset = asset(at: url) else { return nil }
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = downloading
        let side = CGFloat(maxPixelSize)
        let image: NSImage? = await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(
                for: asset, targetSize: CGSize(width: side, height: side), contentMode: .aspectFit, options: options
            ) { image, _ in continuation.resume(returning: image) }
        }
        return image?.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    /// A file Quick Look can open: a copy of the photo, or the video Photos keeps.
    static func previewFile(for url: URL) async -> URL? {
        guard let asset = asset(at: url) else { return nil }
        if asset.mediaType == .video {
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .highQualityFormat
            return await withCheckedContinuation { continuation in
                PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { video, _, _ in
                    continuation.resume(returning: (video as? AVURLAsset)?.url)
                }
            }
        }
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        let data: Data? = await withCheckedContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                continuation.resume(returning: data)
            }
        }
        guard let bytes = data else { return nil }
        // Named like the original, so Quick Look's title reads right.
        let name = PHAssetResource.assetResources(for: asset).first?.originalFilename ?? "Photo.jpg"
        let file = FileManager.default.temporaryDirectory
            .appending(path: "Toss Previews/\(asset.localIdentifier.replacingOccurrences(of: "/", with: "-"))", directoryHint: .isDirectory)
            .appending(path: name)
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try bytes.write(to: file)
            return file
        } catch {
            return nil
        }
    }

    // MARK: Removing

    /// Asks Photos to move these to Recently Deleted. Photos shows its own confirmation first;
    /// throws when the person cancels it.
    static func delete(_ urls: [URL]) async throws {
        let identifiers = urls.compactMap(\.libraryAssetIdentifier)
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: identifiers, options: nil)
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assets)
        }
    }

    private static func asset(at url: URL) -> PHAsset? {
        url.libraryAssetIdentifier.flatMap { PHAsset.fetchAssets(withLocalIdentifiers: [$0], options: nil).firstObject }
    }
}
