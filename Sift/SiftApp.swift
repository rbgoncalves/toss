import SwiftUI

@main
struct SiftApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Sift", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 860, minHeight: 620)
        }
        .defaultSize(width: 1060, height: 700)
        .commands { SiftCommands(model: model) }
    }
}

struct SiftCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Scan Again") {
                Task { await model.scan() }
            }
            .keyboardShortcut("r")
            .disabled(model.isScanning)

            Button("Show Hidden Items Again") {
                Task { await model.showHiddenItems() }
            }
            .disabled(model.isScanning)
        }
        // Sift has no text editing, so Undo only ever means "put back what was trashed".
        CommandGroup(replacing: .undoRedo) {
            Button("Undo Move to Trash") {
                Task { await model.undoLastTrash() }
            }
            .keyboardShortcut("z")
            .disabled(!model.canUndo)
        }
    }
}
