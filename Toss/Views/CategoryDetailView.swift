import AppKit
import TossCore
import SwiftUI

struct CategoryDetailView: View {
    let category: CleanupCategory
    @Environment(AppModel.self) private var model
    @FocusState private var hasKeyboardFocus: Bool

    var body: some View {
        let findings = model.findings(in: category)

        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header(isEmpty: findings.isEmpty)
                    if findings.isEmpty {
                        emptyState
                            .frame(maxWidth: .infinity)
                            .padding(.top, 80)
                    } else {
                        VStack(spacing: 10) {
                            // A group that's alone can't be hidden: there's nothing else to look at.
                            ForEach(findings) { FindingCard(finding: $0, isCollapsible: findings.count > 1) }
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 96) // room for the floating bar
            }
            // Arrow keys move through items, Return or X selects, Escape lets go. Space is Quick Look.
            .focusable()
            .focusEffectDisabled()
            .focused($hasKeyboardFocus)
            .onAppear { hasKeyboardFocus = true }
            .onKeyPress(keys: [.downArrow, .rightArrow]) { _ in move(1, proxy) }
            .onKeyPress(keys: [.upArrow, .leftArrow]) { _ in move(-1, proxy) }
            .onKeyPress(keys: [.return]) { _ in
                model.toggleFocused()
                return .handled
            }
            .onKeyPress(characters: ["x"]) { _ in
                model.toggleFocused()
                return .handled
            }
            .onKeyPress(keys: [.escape]) { _ in
                model.clearFocus()
                return .handled
            }
        }
    }

    private func move(_ delta: Int, _ proxy: ScrollViewProxy) -> KeyPress.Result {
        model.moveFocus(by: delta)
        if let url = model.focusedURL {
            Motion.animate(.snappy(duration: 0.2)) { proxy.scrollTo(url) }
        }
        return .handled
    }

    private func header(isEmpty: Bool) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                Text(category.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.secondary)
                Text(model.size(of: category).formatted(.byteCount(style: .file)))
                    .font(Theme.mono(34, weight: .semibold))
                    .contentTransition(.numericText())
                Text(category.summary)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.tertiary)
            }
            Spacer()
            if !isEmpty {
                HStack(spacing: 8) {
                    if model.hasSafeAndReview(in: category) && !model.isEverythingChecked(in: category) {
                        Button("Select safe") { model.checkSafe(in: category) }
                            .help("Select only what's redundant or rebuildable")
                    }
                    Button(model.isEverythingChecked(in: category) ? "Select none" : "Select all") {
                        if model.isEverythingChecked(in: category) {
                            model.uncheckAll(in: category)
                        } else {
                            model.checkAll(in: category)
                        }
                    }
                    .help(model.isEverythingChecked(in: category) ? "Select none (⇧⌘A)" : "Select all (⌘A)")
                    if !category.deletesPermanently {
                        Button("Keep or toss") { model.review = .category(category) }
                            .keyboardShortcut("r", modifiers: [.command, .shift])
                            .help("Go through the items one at a time, like a deck of cards (⇧⌘R)")
                    }
                }
                .buttonStyle(.toss)
            }
        }
        .padding(.top, 44)
        .padding(.bottom, 24)
    }

    @ViewBuilder
    private var emptyState: some View {
        VStack(spacing: 10) {
            if model.isPending(category) {
                ProgressView().controlSize(.small)
                Text("Scanning…").foregroundStyle(Theme.tertiary)
            } else if model.permissionIssue(in: category) != nil {
                Image(systemName: "lock").font(.system(size: 22)).foregroundStyle(Theme.tertiary)
                Text("Toss can't read this folder.").foregroundStyle(Theme.secondary)
                Button("Open Privacy Settings") { PrivacySettings.openFullDiskAccess() }
                    .buttonStyle(.toss)
            } else {
                Image(systemName: "checkmark").font(.system(size: 22)).foregroundStyle(Theme.accent)
                Text(category == .trash ? "The Trash is empty" : "Nothing left to toss").foregroundStyle(Theme.secondary)
            }
        }
        .font(.system(size: 13))
    }
}

/// A sub-group as a card. Clicking the card opens it; the circle on the left selects it.
/// A card that can't collapse (the only group in view) is always open, and clicking its header selects it.
private struct FindingCard: View {
    let finding: Finding
    var isCollapsible = true
    @Environment(AppModel.self) private var model
    @State private var isHovered = false

    var body: some View {
        let state = model.state(of: finding)
        let isExpanded = !isCollapsible || model.isExpanded(finding)

        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { model.toggle(finding) } label: {
                    CheckMark(state: state)
                        .frame(width: 48, height: 58)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(state == .on ? "Deselect all \(finding.items.count)" : "Select all \(finding.items.count)")
                .accessibilityLabel("Select \(finding.title)")
                .accessibilityAddTraits(state == .on ? .isSelected : [])

                Button {
                    if isCollapsible { model.setExpanded(finding, !isExpanded) } else { model.toggle(finding) }
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(finding.title)
                                    .font(.system(size: 13.5, weight: .medium))
                                if finding.confidence == .safe && !finding.category.deletesPermanently {
                                    SafeTag()
                                }
                            }
                            Text("\(AppModel.count(finding.items.count)) · \(finding.reason)")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.tertiary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 12)
                        Text(finding.totalSize.formatted(.byteCount(style: .file)))
                            .font(Theme.mono(12.5))
                            .foregroundStyle(Theme.secondary)
                        if isCollapsible {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Theme.secondary)
                                .rotationEffect(.degrees(isExpanded ? 0 : -90))
                                .frame(width: 28)
                        }
                    }
                    .padding(.trailing, isCollapsible ? 10 : 16)
                    .frame(minHeight: 58)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(finding.title), \(AppModel.count(finding.items.count))")
                .accessibilityHint(isCollapsible ? (isExpanded ? "Hides the items" : "Shows the items") : (state == .on ? "Deselects all" : "Selects all"))
                .help(isCollapsible ? "" : (state == .on ? "Deselect all \(finding.items.count)" : "Select all \(finding.items.count)"))
            }
            .onHover { isHovered = $0 }

            if isExpanded {
                Rectangle().fill(Theme.border).frame(height: 1)
                FindingItems(finding: finding)
            }
        }
        .background(state == .off ? (isHovered ? Theme.raised : Theme.surface) : Theme.accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(state == .off ? Theme.border : Theme.accent.opacity(0.35))
        }
    }
}

/// A group's files: a grid of thumbnails for pictures, rows for everything else.
private struct FindingItems: View {
    let finding: Finding

    var body: some View {
        if finding.category.isVisual {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 118, maximum: 160), spacing: 10)], spacing: 12) {
                ForEach(finding.items) { ThumbnailTile(item: $0, finding: finding).id($0.url) }
            }
            .padding(14)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(finding.items) { ItemRow(item: $0, finding: finding).id($0.url) }
            }
            .padding(.vertical, 4)
        }
    }
}

/// Marks suggestions that are redundant or rebuildable, so they can go without much thought.
private struct SafeTag: View {
    var body: some View {
        Text("Safe")
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Theme.accent.opacity(0.12), in: Capsule())
            .help("Redundant or rebuildable: safe to remove")
    }
}

private struct ItemRow: View {
    let item: FileItem
    let finding: Finding
    @Environment(AppModel.self) private var model
    @State private var isHovered = false

    var body: some View {
        let isChecked = model.isChecked(item)
        let isFocused = model.focusedURL == item.url

        Button(action: select) {
            HStack(spacing: 10) {
                CheckMark(state: isChecked ? .on : .off)
                Thumbnail(url: item.url, size: 22)
                    .frame(width: 22, height: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name)
                        .font(.system(size: 12.5))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 12)
                Text(item.size.formatted(.byteCount(style: .file)))
                    .font(Theme.mono(11.5))
                    .foregroundStyle(Theme.tertiary)
            }
            .padding(.horizontal, 14)
            .frame(height: 42)
            .background(isFocused ? Theme.accent.opacity(0.08) : isHovered ? Theme.hover : .clear)
            .overlay(alignment: .leading) {
                if isFocused { Rectangle().fill(Theme.accent).frame(width: 2) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
            model.hover(item.url, hovering)
        }
        // A double-click is two clicks, which select and deselect, so the selection is left as it was.
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.preview(item.url) })
        .contextMenu { ItemMenu(item: item, finding: finding) }
        .help(item.url.path)
        .accessibilityLabel(item.name)
        .accessibilityValue(subtitle)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }

    /// Why it's here, and where it is. Dev cache paths and the Trash already say where.
    private var subtitle: String {
        let detail = item.detail ?? ""
        if detail.hasPrefix("~/") || finding.category == .trash { return detail }
        return [detail, model.folder(of: item.url)].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func select() {
        model.toggle(item, in: finding, extendingSelection: NSEvent.modifierFlags.contains(.shift))
    }
}

private struct ThumbnailTile: View {
    let item: FileItem
    let finding: Finding
    @Environment(AppModel.self) private var model
    @State private var isHovered = false

    var body: some View {
        let isChecked = model.isChecked(item)
        let isFocused = model.focusedURL == item.url

        Button {
            model.toggle(item, in: finding, extendingSelection: NSEvent.modifierFlags.contains(.shift))
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                // The box sets the size; the picture fills it without pushing it wider.
                Theme.raised
                    .frame(height: 92)
                    .frame(maxWidth: .infinity)
                    .overlay { Thumbnail(url: item.url, size: 140, contentMode: .fill) }
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(isChecked || isFocused ? Theme.accent : Theme.border, lineWidth: isChecked ? 2 : 1)
                    }
                    .overlay(alignment: .topLeading) {
                        if isChecked || isHovered || isFocused {
                            CheckMark(state: isChecked ? .on : .off)
                                .background(Circle().fill(.black.opacity(0.4)))
                                .padding(7)
                        }
                    }
                Text(item.name)
                    .font(.system(size: 11))
                    .foregroundStyle(isFocused ? Theme.text : Theme.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovered = hovering
            model.hover(item.url, hovering)
        }
        // A double-click is two clicks, which select and deselect, so the selection is left as it was.
        .simultaneousGesture(TapGesture(count: 2).onEnded { model.preview(item.url) })
        .contextMenu { ItemMenu(item: item, finding: finding) }
        .help([item.detail, model.folder(of: item.url)].compactMap { $0 }.joined(separator: " · "))
        .accessibilityLabel(item.name)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }
}

private struct ItemMenu: View {
    let item: FileItem
    let finding: Finding
    @Environment(AppModel.self) private var model

    var body: some View {
        let inLibrary = model.isInLibrary(item.url)
        Button("Quick Look") { model.preview(item.url) }
        if !inLibrary {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
        }
        if let kept = item.keptCopy {
            Divider()
            Button("Keep This Copy Instead") { model.keepThisCopy(item, in: finding) }
            if !inLibrary {
                Button("Show Kept Copy in Finder") { NSWorkspace.shared.activateFileViewerSelecting([kept]) }
            }
        }
    }
}
