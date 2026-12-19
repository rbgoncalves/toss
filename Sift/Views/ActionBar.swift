import SiftCore
import SwiftUI

/// Bottom bar: what is selected, and the bulk actions on it.
struct ActionBar: View {
    let category: CleanupCategory
    @Environment(AppModel.self) private var model

    var body: some View {
        let items = model.checkedItems(in: category)

        HStack(spacing: 10) {
            if let notice = model.notice {
                Text(notice.message)
                    .lineLimit(2)
                if notice.canUndo {
                    Button("Undo") { Task { await model.undoLastTrash() } }
                        .buttonStyle(.link)
                }
            } else if !items.isEmpty {
                Text("\(items.count) selected · \(items.totalSize.formatted(.byteCount(style: .file)))")
                    .monospacedDigit()
            }

            Spacer()

            Button("Keep") { model.keepChecked(in: category) }
                .help("Don't suggest the selected items again")
                .disabled(items.isEmpty)

            Button("Move to Trash") { Task { await model.moveCheckedToTrash(in: category) } }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.delete, modifiers: .command)
                .help("Move the selected items to the Trash (⌘⌫)")
                .disabled(items.isEmpty)
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}
