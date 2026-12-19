import Foundation

/// Clutter in the Photos library: old screenshots, lookalike shots, and large videos.
/// Favorites are never suggested. Nothing runs until the person connects the library.
public struct PhotoLibraryRule: Rule {
    public let category = CleanupCategory.photoLibrary

    public init() {}

    public func run(in context: ScanContext) async throws -> [Finding] {
        guard let library = context.photoLibrary else { return [] }
        let assets = try await library.assets()
        return await screenshots(assets, library, context) + similar(assets, library, context) + videos(assets, library, context)
    }

    private func screenshots(_ assets: [LibraryAsset], _ library: any PhotoLibrary, _ context: ScanContext) async -> [Finding] {
            let old = assets.filter {
                $0.kind == .screenshot && !$0.isFavorite && context.now.timeIntervalSince($0.created) > context.staleDownloadAfter
            }
            var items: [FileItem] = []
            for asset in old {
                let file = await library.file(of: asset)
                items.append(FileItem(url: asset.url, size: file.size, detail: "Taken \(Describe.relative(asset.created, to: context.now))", title: file.name))
            }
            return finding(
                id: "library.screenshots",
                title: "Screenshots older than \(Describe.period(context.staleDownloadAfter))",
                reason: "Most screenshots are only needed for a moment.",
                items: items.sorted { $0.size > $1.size }
            )
    }

    private func similar(_ assets: [LibraryAsset], _ library: any PhotoLibrary, _ context: ScanContext) async -> [Finding] {
            var names: [URL: String] = [:]
            var candidates: [SimilarPhotos.Candidate] = []
            for asset in assets where asset.kind == .photo {
                candidates.append(SimilarPhotos.Candidate(
                    url: asset.url, date: asset.created, pixels: asset.pixels,
                    size: SimilarPhotos.minimumSize, // looked up below, only for what's listed
                    group: URL(filePath: "/"), isFavorite: asset.isFavorite
                ))
            }
            let byURL = Dictionary(assets.map { ($0.url, $0) }, uniquingKeysWith: { a, _ in a })
            var items = await SimilarPhotos.copies(among: candidates, context: context) { candidate in
                await byURL[candidate.url].asyncMap { await library.image(of: $0, maxPixelSize: SimilarPhotos.printSize) }
            }
            // A favorite always stays, even when it isn't the one picked to keep.
            items.removeAll { byURL[$0.url]?.isFavorite == true }
            for index in items.indices {
                guard let asset = byURL[items[index].url] else { continue }
                let file = await library.file(of: asset)
                items[index].size = file.size
                items[index].title = file.name
                if let kept = items[index].keptCopy, let keptAsset = byURL[kept] {
                    if names[kept] == nil { names[kept] = await library.file(of: keptAsset).name }
                    let keptName = names[kept] ?? kept.lastPathComponent
                    items[index].detail = "Looks like \(keptName)"
                }
            }
            return finding(
                id: "library.similar",
                title: "Similar shots",
                reason: "Shots that look nearly the same, taken minutes apart. The sharpest of each set stays.",
                items: items.sorted { $0.size > $1.size }
            )
    }

    private func videos(_ assets: [LibraryAsset], _ library: any PhotoLibrary, _ context: ScanContext) async -> [Finding] {
            var items: [FileItem] = []
            for asset in assets where asset.kind == .video && !asset.isFavorite {
                let file = await library.file(of: asset)
                guard file.size >= context.largeFileThreshold else { continue }
                items.append(FileItem(url: asset.url, size: file.size, detail: "Recorded \(Describe.relative(asset.created, to: context.now))", title: file.name))
            }
            return finding(
                id: "library.videos",
                title: "Videos over \(context.largeFileThreshold.formatted(.byteCount(style: .file)))",
                reason: "Videos take the most space in a library. Keep the ones that matter.",
                items: items.sorted { $0.size > $1.size }
            )
    }

    private func finding(id: String, title: String, reason: String, items: [FileItem]) -> [Finding] {
        guard !items.isEmpty else { return [] }
        return [Finding(id: id, category: category, title: title, reason: reason, confidence: .review, items: items)]
    }
}

extension Optional {
    func asyncMap<T>(_ transform: (Wrapped) async -> T?) async -> T? {
        guard let self else { return nil }
        return await transform(self)
    }
}
