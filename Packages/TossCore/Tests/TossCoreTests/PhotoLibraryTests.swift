import CoreGraphics
import Foundation
import Testing
@testable import TossCore

/// A library in memory: assets with names and sizes, and no pictures.
private struct FakeLibrary: PhotoLibrary {
    var entries: [(asset: LibraryAsset, name: String, size: Int64)]

    func assets() async throws -> [LibraryAsset] { entries.map(\.asset) }
    func file(of asset: LibraryAsset) async -> (name: String, size: Int64) {
        let entry = entries.first { $0.asset == asset }!
        return (entry.name, entry.size)
    }
    func image(of asset: LibraryAsset, maxPixelSize: Int) async -> CGImage? { nil }
}

private func asset(_ id: String, _ kind: LibraryAsset.Kind, daysAgo: Double, favorite: Bool = false) -> LibraryAsset {
    LibraryAsset(url: URL(libraryAsset: id), kind: kind, created: .now.addingTimeInterval(-daysAgo * 86_400), pixels: 1_000, isFavorite: favorite)
}

struct PhotoLibraryTests {
    @Test func looksOnlyOnceConnected() async throws {
        let sandbox = try Sandbox()
        #expect(try await PhotoLibraryRule().run(in: sandbox.context()).isEmpty)
    }

    @Test func suggestsOldScreenshotsButNotFavorites() async throws {
        var context = try Sandbox().context()
        context.photoLibrary = FakeLibrary(entries: [
            (asset("A/L0/001", .screenshot, daysAgo: 90), "IMG_0001.PNG", 2_000),
            (asset("A/L0/002", .screenshot, daysAgo: 90, favorite: true), "IMG_0002.PNG", 3_000),
            (asset("A/L0/003", .screenshot, daysAgo: 2), "IMG_0003.PNG", 4_000),
            (asset("A/L0/004", .photo, daysAgo: 90), "IMG_0004.HEIC", 5_000),
        ])

        let screenshots = try await PhotoLibraryRule().run(in: context).filter { $0.id == "library.screenshots" }
        #expect(screenshots.flatMap(\.items).map(\.name) == ["IMG_0001.PNG"])
        #expect(screenshots[0].items[0].url.libraryAssetIdentifier == "A/L0/001")
        #expect(screenshots[0].confidence == .review)
    }

    @Test func suggestsLargeVideosBiggestFirst() async throws {
        var context = try Sandbox().context()
        context.largeFileThreshold = 1_000
        context.photoLibrary = FakeLibrary(entries: [
            (asset("v1", .video, daysAgo: 10), "Small.MOV", 500),
            (asset("v2", .video, daysAgo: 10), "Big.MOV", 9_000),
            (asset("v3", .video, daysAgo: 10), "Bigger.MOV", 12_000),
            (asset("v4", .video, daysAgo: 10, favorite: true), "Wedding.MOV", 90_000),
        ])

        let videos = try await PhotoLibraryRule().run(in: context).filter { $0.id == "library.videos" }
        #expect(videos.flatMap(\.items).map(\.name) == ["Bigger.MOV", "Big.MOV"])
    }

    @Test func findsSimilarShotsAcrossTheLibrary() async throws {
        let sandbox = try Sandbox()
        let shot = Date.now.addingTimeInterval(-30 * 86_400)
        try sandbox.photo("Library/originals/0/IMG_1.jpg", scene: 0, take: 0, modified: shot)
        try sandbox.photo("Library/originals/1/IMG_2.jpg", scene: 0, take: 1, width: 960, modified: shot.addingTimeInterval(3))
        try sandbox.photo("Library/originals/2/IMG_3.jpg", scene: 1, modified: shot.addingTimeInterval(6))
        try sandbox.photo("Library/originals/3/Screenshot 1.png", scene: 0, modified: shot.addingTimeInterval(9))
        var context = try sandbox.context()
        context.photoLibrary = FolderPhotoLibrary(folder: sandbox.root.appending(path: "Library"))

        let similar = try await PhotoLibraryRule().run(in: context).filter { $0.id == "library.similar" }
        // Across folders: a library has no folders that matter. Screenshots aren't compared.
        #expect(similar.flatMap(\.items).map(\.name) == ["IMG_1.jpg"])
        #expect(similar[0].items[0].detail == "Looks like IMG_2.jpg")
    }

    @Test func fileScanSkipsTheLibrary() async throws {
        let sandbox = try Sandbox()
        try sandbox.file("Pictures/Photos Library.photoslibrary/originals/a.jpg", bytes: 600_000)
        try sandbox.file("Pictures/Photos Library.photoslibrary/originals/b.jpg", bytes: 600_000)
        #expect(try await DuplicateRule().run(in: sandbox.context()).isEmpty)
    }

    @Test func assetAddressesRoundTrip() {
        #expect(URL(libraryAsset: "9F1C-22/L0/001").libraryAssetIdentifier == "9F1C-22/L0/001")
        #expect(URL(filePath: "/tmp/a.jpg").libraryAssetIdentifier == nil)
    }
}
