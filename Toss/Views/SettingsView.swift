import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Preferences.Key.deleteImmediately) private var deleteImmediately = false
    @AppStorage(Preferences.Key.staleDays) private var staleDays = Preferences.defaultStaleDays
    @AppStorage(Preferences.Key.inactiveDays) private var inactiveDays = Preferences.defaultInactiveDays
    @AppStorage(Preferences.Key.largeFileMB) private var largeFileMB = Preferences.defaultLargeFileMB
    @AppStorage(Preferences.Key.appearance) private var appearance = Preferences.Appearance.system

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Look", selection: $appearance) {
                    ForEach(Preferences.Appearance.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            Section {
                Picker("Selected files", selection: $deleteImmediately) {
                    Text("Move to the Trash").tag(false)
                    Text("Delete immediately").tag(true)
                }
                .pickerStyle(.radioGroup)
            } header: {
                Text("Removing files")
            } footer: {
                Text(deleteImmediately
                    ? "Files are gone for good: no Undo and no Trash. Toss always asks before deleting."
                    : "You can undo, or put files back from the Trash. Space is freed once they're deleted from the Trash.")
                    .foregroundStyle(deleteImmediately ? Theme.danger : .secondary)
            }

            Section("Suggestions") {
                Picker("Downloads, screenshots and images older than", selection: $staleDays) {
                    ForEach([7, 14, 30, 90], id: \.self) { Text("\($0) days").tag($0) }
                }
                Picker("Projects and large files untouched for", selection: $inactiveDays) {
                    Text("1 month").tag(30)
                    Text("3 months").tag(90)
                    Text("6 months").tag(180)
                    Text("1 year").tag(365)
                }
                Picker("Large files are at least", selection: $largeFileMB) {
                    // The demo sets 20 MB at launch, which isn't a preset, so the current value is always listed.
                    ForEach(Set([100, 200, 500, 1000, largeFileMB]).sorted(), id: \.self) {
                        Text($0 >= 1000 ? "\($0 / 1000) GB" : "\($0) MB").tag($0)
                    }
                }
            }

            Section("Ignored items") {
                LabeledContent(model.ignoredCount == 0
                    ? "Nothing ignored"
                    : "\(AppModel.count(model.ignoredCount)) won't be suggested") {
                    Button("Show Again") { Task { await model.showIgnoredItems() } }
                        .disabled(model.ignoredCount == 0 || model.isScanning)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        // New limits mean different suggestions.
        .onChange(of: staleDays) { rescan() }
        .onChange(of: inactiveDays) { rescan() }
        .onChange(of: largeFileMB) { rescan() }
    }

    private func rescan() {
        Task { await model.scan(force: true) }
    }
}
