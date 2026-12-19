import QuickLook
import TossCore
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Preferences.Key.hasSeenWelcome) private var hasSeenWelcome = false

    var body: some View {
        @Bindable var model = model

        HStack(spacing: 0) {
            SidebarView()
                .frame(width: 232)
            Rectangle()
                .fill(Theme.border)
                .frame(width: 1)
            ZStack(alignment: .bottom) {
                if let category = model.selectedCategory {
                    CategoryDetailView(category: category)
                        .id(category)
                }
                SelectionBar()
                    .padding(.bottom, 18)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
        }
        .ignoresSafeArea()
        .foregroundStyle(Theme.text)
        .preferredColorScheme(.dark)
        .background {
            // Space previews the item the arrow keys are on, or the one under the pointer, like in Finder.
            Button("Quick Look") { model.previewURL = model.previewURL == nil ? model.quickLookTarget : nil }
                .keyboardShortcut(.space, modifiers: [])
                .hidden()
        }
        .sheet(item: $model.reviewCategory) { category in
            ReviewDeckView(category: category, items: model.reviewItems(in: category))
                .presentationBackground(Theme.background)
        }
        .sheet(isPresented: Binding(get: { !hasSeenWelcome }, set: { if !$0 { hasSeenWelcome = true } })) {
            WelcomeView()
                .presentationBackground(Theme.background)
        }
        .quickLookPreview($model.previewURL)
        .alert(deletionTitle, isPresented: Binding(
            get: { !model.pendingDeletion.isEmpty },
            set: { if !$0 { model.pendingDeletion = [] } }
        )) {
            Button("Delete", role: .destructive) {
                // Read the items now: closing the alert clears them.
                let items = model.pendingDeletion
                Task { await model.delete(items) }
            }
            Button("Cancel", role: .cancel) { model.pendingDeletion = [] }
        } message: {
            Text("This frees \(model.pendingDeletion.totalSize.formatted(.byteCount(style: .file))). You can't undo this.")
        }
        .task {
            if model.phase == .idle { await model.scan() }
        }
    }

    private var deletionTitle: String {
        let items = model.pendingDeletion
        return items.count == 1 ? "Delete “\(items[0].name)” permanently?" : "Delete \(items.count) items permanently?"
    }
}
