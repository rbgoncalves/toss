import Foundation
import Testing
@testable import TossCore

struct TrashTests {
    @Test func listsWhatIsInTheTrashBiggestFirst() async throws {
        let sandbox = try Sandbox()
        try sandbox.file(".Trash/notes.txt", bytes: 100)
        try sandbox.file(".Trash/Old Project/big.bin", bytes: 50_000)
        try sandbox.file(".Trash/.DS_Store")

        let findings = try await TrashRule().run(in: sandbox.context())

        let trash = try #require(findings.finding("trash.items"))
        #expect(trash.items.map(\.name) == ["Old Project", "notes.txt"])
        #expect(trash.category.deletesPermanently)
    }

    @Test func anEmptyTrashShowsNothing() async throws {
        let sandbox = try Sandbox()
        try sandbox.file(".Trash/.DS_Store")
        #expect(try await TrashRule().run(in: sandbox.context()).isEmpty)
    }

    @Test func movesIntoAGivenTrashFolderAndBack() throws {
        let sandbox = try Sandbox()
        let trash = sandbox.root.appending(path: ".Trash", directoryHint: .isDirectory)
        let first = try sandbox.file("Desktop/shot.png")
        try sandbox.file(".Trash/shot.png") // already taken: the new one gets a number

        let result = Trasher.moveToTrash([first], trash: trash)

        #expect(result.failures.isEmpty)
        #expect(result.trashed.first?.trashed?.lastPathComponent == "shot 2.png")
        #expect(!FS.exists(first))

        #expect(Trasher.restore(result.trashed).isEmpty)
        #expect(FS.exists(first))
    }

    @Test func deletesPermanently() throws {
        let sandbox = try Sandbox()
        let file = try sandbox.file(".Trash/old.zip")
        let folder = try sandbox.folder(".Trash/Old Folder")
        try sandbox.file(".Trash/Old Folder/inner.txt")

        #expect(Trasher.deletePermanently([file, folder]).isEmpty)
        #expect(!FS.exists(file) && !FS.exists(folder))
    }
}
