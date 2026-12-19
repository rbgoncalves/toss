import QuickLook
import SiftCore
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 230, max: 300)
        } detail: {
            if let category = model.selectedCategory {
                CategoryDetailView(category: category)
            } else {
                ContentUnavailableView("Choose a group", systemImage: "sidebar.left")
            }
        }
        .toolbar {
            ToolbarItem {
                if model.isScanning {
                    ProgressView().controlSize(.small)
                } else {
                    Button("Scan Again", systemImage: "arrow.clockwise") {
                        Task { await model.scan() }
                    }
                    .help("Scan again (⌘R)")
                }
            }
        }
        .sheet(item: $model.reviewCategory) { category in
            ReviewDeckView(category: category, items: model.reviewItems(in: category))
        }
        .quickLookPreview($model.previewURL)
        .task {
            if model.phase == .idle { await model.scan() }
        }
    }
}
