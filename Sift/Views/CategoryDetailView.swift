import SiftCore
import SwiftUI

struct CategoryDetailView: View {
    let category: CleanupCategory
    @Environment(AppModel.self) private var model

    var body: some View {
        let findings = model.findings(in: category)

        VStack(spacing: 0) {
            header
            Divider()
            if !findings.isEmpty {
                List(findings) { FindingRow(finding: $0) }
                    .listStyle(.inset)
                    .scrollContentBackground(.hidden)
            } else {
                emptyState
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(category.title)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ActionBar(category: category)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.size(of: category).formatted(.byteCount(style: .file)))
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(category.summary)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Review One by One") { model.reviewCategory = category }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .help("Keep or trash each item, one at a time (⇧⌘R)")
                .disabled(model.itemCount(in: category) == 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.isPending(category) {
            ProgressView()
        } else if model.permissionIssue(in: category) != nil {
            ContentUnavailableView {
                Label("Sift can't read this folder", systemImage: "lock")
            } description: {
                Text("Give Sift Full Disk Access in System Settings, then scan again.")
            } actions: {
                Button("Open Privacy Settings") { PrivacySettings.openFullDiskAccess() }
            }
        } else {
            ContentUnavailableView("Nothing to clean up", systemImage: "checkmark.circle")
        }
    }
}

/// One sub-group: a checkbox for all its items, the reason, and its files when opened.
/// No disclosure triangle: the whole row toggles, and a chevron at the end shows the state.
private struct FindingRow: View {
    let finding: Finding
    @Environment(AppModel.self) private var model
    @State private var isExpanded = false

    var body: some View {
        header
        if isExpanded {
            if finding.category.isVisual {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120, maximum: 160), spacing: 12)], spacing: 12) {
                    ForEach(finding.items) { ThumbnailTile(item: $0) }
                }
                .padding(.leading, 28)
                .padding(.vertical, 6)
            } else {
                ForEach(finding.items) { ItemRow(item: $0).padding(.leading, 28) }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            // A native checkbox that shows "mixed" when only some items are ticked.
            Toggle(sources: itemBindings, isOn: \.self) { EmptyView() }
                .toggleStyle(.checkbox)
                .labelsHidden()
                .accessibilityLabel(finding.title)

            VStack(alignment: .leading, spacing: 2) {
                Text(finding.title)
                Text("^[\(finding.items.count) item](inflect: true) · \(finding.reason)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)
            Text(finding.totalSize.formatted(.byteCount(style: .file)))
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.snappy) { isExpanded.toggle() } }
        .accessibilityAction(named: isExpanded ? "Collapse" : "Expand") { isExpanded.toggle() }
    }

    private var itemBindings: [Binding<Bool>] {
        finding.items.map { model.isCheckedBinding($0) }
    }
}

private struct ThumbnailTile: View {
    let item: FileItem
    @Environment(AppModel.self) private var model

    var body: some View {
        let isChecked = model.isChecked(item)

        VStack(alignment: .leading, spacing: 4) {
            Thumbnail(url: item.url, size: 140, contentMode: .fill)
                .frame(height: 96)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(isChecked ? Color.accentColor : .secondary.opacity(0.2), lineWidth: isChecked ? 2.5 : 1)
                }
            Text(item.name)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.previewURL = item.url }
        .onTapGesture { model.setChecked(item, !isChecked) }
        .contextMenu { ItemMenu(item: item) }
        .help(item.detail ?? item.name)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChecked ? [.isButton, .isSelected] : .isButton)
    }
}

private struct ItemRow: View {
    let item: FileItem
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 8) {
            Toggle(isOn: model.isCheckedBinding(item)) { EmptyView() }
                .toggleStyle(.checkbox)
                .labelsHidden()
                .accessibilityLabel(item.name)

            Thumbnail(url: item.url, size: 24)
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let detail = item.detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 12)
            Text(item.size.formatted(.byteCount(style: .file)))
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.previewURL = item.url }
        .contextMenu { ItemMenu(item: item) }
        .help(item.url.path)
    }
}

private struct ItemMenu: View {
    let item: FileItem
    @Environment(AppModel.self) private var model

    var body: some View {
        Button("Quick Look") { model.previewURL = item.url }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
    }
}
