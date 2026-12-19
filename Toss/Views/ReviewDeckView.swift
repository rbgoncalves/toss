import AVKit
import QuickLook
import TossCore
import SwiftUI
import UniformTypeIdentifiers

/// Go through a group one item at a time: swipe or press ← to trash, → to keep, ↓ to skip.
/// Nothing happens to any file until the summary at the end is confirmed.
struct ReviewDeckView: View {
    let category: CleanupCategory
    let items: [FileItem]

    @Environment(AppModel.self) private var model
    @AppStorage(Preferences.Key.deleteImmediately) private var deleteImmediately = false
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
    /// Plays the current card when it's a video or audio file.
    @State private var player: AVPlayer?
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
            Rectangle().fill(Theme.border).frame(height: 1)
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
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(.leftArrow) { decide(.trash); return .handled }
        .onKeyPress(.rightArrow) { decide(.keep); return .handled }
        .onKeyPress(.downArrow) { decide(.skip); return .handled }
        .onKeyPress(.space) { playOrPreview(); return .handled }
        .onKeyPress(.delete) { undo(); return .handled }
        .quickLookPreview($previewURL)
        .onChange(of: current?.url, initial: true) { _, url in
            player?.pause()
            player = url.flatMap { Self.isPlayable($0) ? AVPlayer(url: $0) : nil }
        }
        .onDisappear { player?.pause() }
    }

    private var header: some View {
        HStack {
            Button("Cancel") { dismiss() }
                .keyboardShortcut(.cancelAction)
            Spacer()
            HStack(spacing: 10) {
                Text("Keep or toss")
                    .font(.system(size: 12.5, weight: .medium))
                Text("\(min(decisions.count + 1, items.count)) / \(items.count)")
                    .font(Theme.mono(12.5))
                    .foregroundStyle(Theme.secondary)
                if !items(.trash).isEmpty {
                    Text("\(items(.trash).totalSize.formatted(.byteCount(style: .file))) to toss")
                        .font(Theme.mono(12.5))
                        .foregroundStyle(deleteImmediately ? Theme.danger : Theme.accent)
                        .contentTransition(.numericText())
                }
            }
            Spacer()
            Button("Finish") { showsSummary = true }
                .disabled(showsSummary || decisions.isEmpty)
        }
        .buttonStyle(.toss(.plain))
        .padding(12)
    }

    // MARK: Deck

    private func deck(_ item: FileItem) -> some View {
        VStack(spacing: 20) {
            Card(item: item, player: player, offset: dragOffset)
                .id(item.url)
                .offset(dragOffset)
                .rotationEffect(.degrees(Double(dragOffset.width) / 25), anchor: .bottom)
                .gesture(drag)
                .onTapGesture(count: 2) { togglePreview() }
                .frame(maxHeight: .infinity)

            HStack(spacing: 24) {
                RoundButton(systemImage: "arrow.uturn.backward", tint: Theme.secondary, size: 40, help: "Undo (⌫)", action: undo)
                    .disabled(decisions.isEmpty)
                RoundButton(systemImage: "trash", tint: Theme.danger, size: 60, help: "Trash (←)") { decide(.trash) }
                RoundButton(systemImage: "checkmark", tint: Theme.accent, size: 60, help: "Keep (→)") { decide(.keep) }
                // Balances the undo button so trash and keep stay centered.
                Color.clear.frame(width: 40, height: 40)
            }

            HStack(spacing: 14) {
                hint("←", deleteImmediately ? "delete" : "trash"); hint("→", "keep"); hint("↓", "skip")
                hint("space", player == nil ? "preview" : "play"); hint("⌫", "undo")
            }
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
            Text(trashing.isEmpty ? "Nothing to remove"
                : deleteImmediately ? "Delete \(AppModel.count(trashing.count)) permanently?"
                : "Move \(AppModel.count(trashing.count)) to the Trash?")
                .font(.title2.weight(.semibold))
            Text(summaryDetail(trashing: trashing, keeping: keeping))
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                Button("Back") { goBack() }
                    .buttonStyle(.toss)
                Button(trashing.isEmpty ? "Done" : deleteImmediately ? "Delete Permanently" : "Move to Trash") {
                    apply(trash: trashing, keep: keeping)
                }
                .buttonStyle(.toss(deleteImmediately && !trashing.isEmpty ? .danger : .primary))
                    .keyboardShortcut(.defaultAction)
            }
            .disabled(isApplying)
            .padding(.top, 8)
        }
        .padding(32)
    }

    private func hint(_ key: String, _ action: String) -> some View {
        HStack(spacing: 5) {
            Kbd(keys: key)
            Text(action).font(.system(size: 11.5)).foregroundStyle(Theme.secondary)
        }
    }

    private func summaryDetail(trashing: [FileItem], keeping: [FileItem]) -> String {
        var lines: [String] = []
        if !trashing.isEmpty {
            lines.append(deleteImmediately
                ? "This frees \(trashing.totalSize.formatted(.byteCount(style: .file))). You can't undo this."
                : "\(trashing.totalSize.formatted(.byteCount(style: .file))) to free once you empty the Trash. You can undo this.")
        }
        if !keeping.isEmpty {
            lines.append("\(AppModel.count(keeping.count)) kept won't be suggested again.")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Actions

    private func decide(_ decision: Decision) {
        guard current != nil, !isAnimating else { return }
        if Motion.reduced {
            decisions.append(decision)
            dragOffset = .zero
            if decisions.count == items.count { showsSummary = true }
            return
        }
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

    static func isPlayable(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .audiovisualContent) == true
    }

    /// Space plays or pauses a video or audio card, and opens Quick Look for anything else.
    private func playOrPreview() {
        guard let player else { return togglePreview() }
        if player.timeControlStatus == .playing { player.pause() } else { player.play() }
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
    let player: AVPlayer?
    let offset: CGSize

    var body: some View {
        VStack(spacing: 12) {
            Group {
                if let player {
                    PlayerView(player: player)
                } else {
                    Thumbnail(url: item.url, size: 360)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 120, maxHeight: 280)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            Text(item.name)
                .font(.title3.weight(.semibold))
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
            Text([item.detail, item.size.formatted(.byteCount(style: .file))].compactMap { $0 }.joined(separator: " · "))
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
        }
        .padding(20)
        .frame(maxWidth: 440, minHeight: 280, maxHeight: 420)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.border))
        // The card tints toward the decision it's being dragged to.
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .fill(offset.width < 0 ? Theme.danger : Theme.accent)
                .opacity(min(Double(abs(offset.width)) / 400, 0.25))
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.4), radius: 20, y: 8)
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
                .background(Theme.surface, in: Circle())
                .overlay(Circle().strokeBorder(Theme.border))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// The system player with its controls, minus keyboard focus: the arrow keys and Space stay with the deck.
private struct PlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = PassivePlayerView()
        view.controlsStyle = .inline
        view.videoGravity = .resizeAspect
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }

    static func dismantleNSView(_ view: AVPlayerView, coordinator: ()) {
        view.player?.pause()
    }

    private final class PassivePlayerView: AVPlayerView {
        override var acceptsFirstResponder: Bool { false }
    }
}
