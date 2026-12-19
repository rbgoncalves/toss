import AppKit
import SwiftUI

@main
struct TossApp: App {
    @State private var model = AppModel()
    @State private var updater = Updater()
    @AppStorage(Preferences.Key.appearance) private var appearance = Preferences.Appearance.system

    var body: some Scene {
        Window("Toss", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 860, minHeight: 620)
                .onChange(of: appearance, initial: true) { appearance.apply() }
        }
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.enabled)
        .defaultSize(width: 1060, height: 700)
        .commands { TossCommands(model: model, updater: updater) }

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

struct TossCommands: Commands {
    let model: AppModel
    let updater: Updater

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Toss") { AboutPanel.show() }
            if updater.isAvailable {
                Button("Check for Updates…") { updater.checkForUpdates() }
                    .disabled(!updater.canCheck)
            }
        }
        CommandGroup(after: .newItem) {
            Button("Scan Again") {
                Task { await model.scan() }
            }
            .keyboardShortcut("r")
            .disabled(model.isScanning)

            Button("Keep or Toss Everything") { model.review = .everything }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                .disabled(model.isScanning || model.worthALookCount == 0)

        }
        // Toss has no text editing, so Select All means "select everything in this group".
        CommandGroup(replacing: .pasteboard) {
            Button("Select All") {
                if let category = model.selectedCategory { model.checkAll(in: category) }
            }
            .keyboardShortcut("a")
            Button("Select None") {
                if let category = model.selectedCategory { model.uncheckAll(in: category) }
            }
            .keyboardShortcut("a", modifiers: [.command, .shift])
        }
        // Undo only ever means "put back what was trashed".
        CommandGroup(replacing: .undoRedo) {
            Button(model.undoTitle) {
                Task { await model.undo() }
            }
            .keyboardShortcut("z")
            .disabled(!model.canUndo)
        }
    }
}

/// The standard About window (name, version and icon come from the app), plus one line on what Toss does.
enum AboutPanel {
    static func show() {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let credits = NSAttributedString(
            string: "Clears out what your Mac collects over time.\nIt only moves files to the Trash, and everything stays on your Mac.",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: paragraph,
            ]
        )
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate()
    }
}
