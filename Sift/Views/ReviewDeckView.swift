import QuickLook
import SiftCore
import SwiftUI

/// Go through a group one item at a time: swipe or press ← to trash, → to keep, ↓ to skip.
/// Nothing happens to any file until the summary at the end is confirmed.
struct ReviewDeckView: View {
    let category: CleanupCategory
    let items: [FileItem]

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    enum Decision {
        case keep, trash, skip
    }

    /// One decision per item, in order; its count is the index of the current card.
    @State private var decisions: [Decision] = []
    @State private var dragOffset: CGSize = .zero
    @State private var isAnimating = false
    @State private var showsSummary = false
    @State private var isApplying = false
    @State private var previewURL: URL?
    @FocusState private var isFocused: Bool

    private static let swipeDistance: CGFloat = 120

    private var current: FileItem? {
        showsSummary || decisions.count >= items.count ? nil : items[decisions.count]
    }

    private func items(_ decision: Decision) -> [FileItem] {
        zip(items, decisions).filter { $0.1 == decision }.map(\.0)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            Group {
                if let item = current {
                    deck(item)
                } else {
                    summary
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 560, idealWidth: 620, minHeight: 540, idealHeight: 660)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(.leftArrow) { decide(.trash); return .handled }
        .onKeyPress(.rightArrow) { decide(.keep); return .handled }
        .onKeyPress(.downArrow) { decide(.skip); return .handled }
        .onKeyPress(.space) { togglePreview(); return .handled }
        .onKeyPress(.delete) { undo(); return .handled }
        .quickLookPreview($previewURL)
    }

    private var header: some View {
        HStack {
            Button("Cancel") { dismiss() }
                .keyboardShortcut(.cancelAction)
            Spacer()
            Text("\(min(decisions.count + 1, items.count)) of \(items.count)")
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer()
            Button("Finish") { showsSummary = true }
                .disabled(showsSummary || decisions.isEmpty)
        }
        .padding(16)
    }

    // MARK: Deck

    private func deck(_ item: FileItem) -> some View {
        VStack(spacing: 20) {
            Card(item: item, offset: dragOffset)
                .id(item.url)
                .offset(dragOffset)
                .rotationEffect(.degrees(Double(dragOffset.width) / 25), anchor: .bottom)
                .gesture(drag)
                .onTapGesture(count: 2) { togglePreview() }
                .frame(maxHeight: .infinity)

            HStack(spacing: 24) {
                RoundButton(systemImage: "arrow.uturn.backward", tint: .secondary, size: 40, help: "Undo (⌫)", action: undo)
                    .disabled(decisions.isEmpty)
                RoundButton(systemImage: "trash", tint: .red, size: 60, help: "Trash (←)") { decide(.trash) }
                RoundButton(systemImage: "checkmark", tint: .green, size: 60, help: "Keep (→)") { decide(.keep) }
                // Balances the undo button so trash and keep stay centered.
                Color.clear.frame(width: 40, height: 40)
            }

            Text("← trash   → keep   ↓ skip   space preview")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(24)
    }

    private var drag: some Gesture {
        DragGesture()
            .onChanged { dragOffset = $0.translation }
            .onEnded { value in
                let moved = value.translation
                if moved.width < -Self.swipeDistance {
                    decide(.trash)
                } else if moved.width > Self.swipeDistance {
                    decide(.keep)
                } else if moved.height > Self.swipeDistance {
                    decide(.skip)
                } else {
                    withAnimation(.spring(duration: 0.3)) { dragOffset = .zero }
                }
            }
    }

    // MARK: Summary

    private var summary: some View {
        let trashing = items(.trash)
        let keeping = items(.keep)

        return VStack(spacing: 16) {
            Text(trashing.isEmpty ? "Nothing to trash" : "Move \(AppModel.count(trashing.count)) to the Trash?")
                .font(.title2.weight(.semibold))
            Text(summaryDetail(trashing: trashing, keeping: keeping))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                Button("Back") { goBack() }
                Button(trashing.isEmpty ? "Done" : "Move to Trash") { apply(trash: trashing, keep: keeping) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
            .disabled(isApplying)
            .padding(.top, 8)
        }
        .padding(32)
    }

    private func summaryDetail(trashing: [FileItem], keeping: [FileItem]) -> String {
        var lines: [String] = []
        if !trashing.isEmpty {
            lines.append("\(trashing.totalSize.formatted(.byteCount(style: .file))) to free. You can undo this.")
        }
        if !keeping.isEmpty {
            lines.append("\(AppModel.count(keeping.count)) kept won't be suggested again.")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Actions

    private func decide(_ decision: Decision) {
        guard current != nil, !isAnimating else { return }
        isAnimating = true
        let target = switch decision {
        case .trash: CGSize(width: -900, height: dragOffset.height)
        case .keep: CGSize(width: 900, height: dragOffset.height)
        case .skip: CGSize(width: dragOffset.width, height: 900)
        }
        withAnimation(.easeIn(duration: 0.2)) { dragOffset = target }
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            decisions.append(decision)
            dragOffset = .zero
            isAnimating = false
            if decisions.count == items.count { showsSummary = true }
        }
    }

    private func undo() {
        guard !decisions.isEmpty, !isAnimating else { return }
        showsSummary = false
        decisions.removeLast()
    }

    /// From the summary, back to the deck. If every card was decided, the last one comes back.
    private func goBack() {
        if decisions.count == items.count { decisions.removeLast() }
        showsSummary = false
    }

    private func togglePreview() {
        previewURL = previewURL == nil ? current?.url : nil
    }

    private func apply(trash: [FileItem], keep: [FileItem]) {
        isApplying = true
        Task {
            await model.applyReview(trash: trash, keep: keep)
            dismiss()
        }
    }
}

private struct Card: View {
    let item: FileItem
    let offset: CGSize

    var body: some View {
        VStack(spacing: 12) {
            Thumbnail(url: item.url, size: 360)
                .frame(maxWidth: .infinity, minHeight: 120, maxHeight: 280)
                .clipShape(RoundedRectangle(cornerRadius: 10))

            Text(item.name)
                .font(.title3.weight(.semibold))
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
            Text([item.detail, item.size.formatted(.byteCount(style: .file))].compactMap { $0 }.joined(separator: " · "))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(20)
        .frame(maxWidth: 440, minHeight: 280, maxHeight: 420)
        .background(.background, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.separator))
        // The card tints toward the decision it's being dragged to.
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .fill(offset.width < 0 ? Color.red : Color.green)
                .opacity(min(Double(abs(offset.width)) / 400, 0.25))
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.1), radius: 10, y: 4)
    }
}

private struct RoundButton: View {
    let systemImage: String
    let tint: Color
    let size: CGFloat
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(.background, in: Circle())
                .overlay(Circle().strokeBorder(.separator))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}
