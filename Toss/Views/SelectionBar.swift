import TossCore
import SwiftUI

/// Floats over the list while something is selected, or right after an action (with Undo).
struct SelectionBar: View {
    @Environment(AppModel.self) private var model
    // Read here so the bar redraws when the setting changes.
    @AppStorage(Preferences.Key.deleteImmediately) private var deleteImmediately = false

    var body: some View {
        let category = model.selectedCategory
        let items = category.map(model.checkedItems(in:)) ?? []

        Group {
            if let notice = model.notice {
                bar {
                    Text(notice.message)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.secondary)
                    if notice.canUndo {
                        Button("Undo") { Task { await model.undo() } }
                            .buttonStyle(.toss)
                            .help("Undo (⌘Z)")
                    }
                }
            } else if let category, !items.isEmpty, model.deletesPermanently(in: category) {
                bar {
                    selectionSummary(items)
                    if !category.deletesPermanently {
                        Button("Ignore") { model.ignoreChecked(in: category) }
                            .buttonStyle(.toss)
                            .help("Don't suggest these again. You can undo, or bring them back in Settings.")
                    }
                    Button {
                        model.requestDeletion(in: category)
                    } label: {
                        HStack(spacing: 6) { Text("Delete Permanently…"); Kbd(keys: "⌘⌫", dark: true) }
                    }
                    .buttonStyle(.toss(.danger))
                    .keyboardShortcut(.delete, modifiers: .command)
                }
            } else if let category, !items.isEmpty {
                bar {
                    selectionSummary(items)
                    Button("Ignore") { model.ignoreChecked(in: category) }
                        .buttonStyle(.toss)
                        .help("Don't suggest these again. You can undo, or bring them back in Settings.")
                    Button {
                        Task { await model.moveCheckedToTrash(in: category) }
                    } label: {
                        HStack(spacing: 6) { Text(category.section == .photos ? "Remove from Photos" : "Move to Trash"); Kbd(keys: "⌘⌫", dark: true) }
                    }
                    .buttonStyle(.toss(.primary))
                    .keyboardShortcut(.delete, modifiers: .command)
                }
            }
        }
        .animation(Motion.reduced ? nil : .snappy(duration: 0.2), value: items.count)
        .animation(Motion.reduced ? nil : .snappy(duration: 0.2), value: model.notice)
    }

    private func selectionSummary(_ items: [FileItem]) -> some View {
        HStack(spacing: 8) {
            Text("\(items.count) selected")
                .font(.system(size: 12.5, weight: .medium))
            Text(items.totalSize.formatted(.byteCount(style: .file)))
                .font(Theme.mono(12))
                .foregroundStyle(Theme.secondary)
        }
        .padding(.trailing, 6)
    }

    private func bar(@ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 10) { content() }
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .frame(height: 46)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.edge))
            .shadow(color: Theme.shadow, radius: 24, y: 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
