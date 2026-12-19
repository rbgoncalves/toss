import AppKit
import SiftCore
import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        List(selection: $model.selectedCategory) {
            ForEach(CleanupCategory.Section.allCases, id: \.self) { section in
                Section(section.rawValue) {
                    ForEach(CleanupCategory.allCases.filter { $0.section == section }) { category in
                        SidebarRow(category: category)
                            .tag(category as CleanupCategory?)
                    }
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { summary }
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(model.totalSize.formatted(.byteCount(style: .file)))
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text(model.isScanning ? "Scanning…" : "to reclaim")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var footer: some View {
        if let demoHome = model.demoHome {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Demo folder").fontWeight(.medium)
                    Text(demoHome.path).lineLimit(1).truncationMode(.middle)
                }
            } icon: {
                Image(systemName: "testtube.2")
            }
            .font(.caption)
            .foregroundStyle(.orange)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .help("Sift is scanning a stand-in home folder, not yours.")
        }
    }
}

private struct SidebarRow: View {
    let category: CleanupCategory
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack {
            Label(category.title, systemImage: category.systemImage)
            Spacer()
            if model.isPending(category) {
                ProgressView().controlSize(.mini)
            } else if model.permissionIssue(in: category) != nil {
                Image(systemName: "lock").foregroundStyle(.secondary)
            } else if model.size(of: category) > 0 {
                Text(model.size(of: category).formatted(.byteCount(style: .file)))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }
}

enum PrivacySettings {
    static func openFullDiskAccess() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
    }
}
