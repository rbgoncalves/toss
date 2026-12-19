import AVKit
import QuickLook
import TossCore
import SwiftUI
import UniformTypeIdentifiers

/// Go through items one at a time: swipe or press ← to trash, → to keep, ↓ to skip.
/// Nothing happens to any file until the summary at the end is confirmed.
/// It covers one category, or everything worth a look, with each card saying where it was found.
struct ReviewDeckView: View {
    /// Both change in place when the deck goes on to the next group, so the sheet stays put.
    @State private var scope: ReviewScope
    @State private var cards: [DeckItem]
    private var items: [FileItem] { cards.map(\.item) }

    init(scope: ReviewScope, cards: [DeckItem]) {
        _scope = State(initialValue: scope)
        _cards = State(initialValue: cards)
    }

    @Environment(AppModel.self) private var model
    @AppStorage(Preferences.Key.deleteImmediately) private var deleteImmediately = false
    /// Photos items go to Recently Deleted whatever the setting, so a Photos deck never deletes for good.
    private var deletes: Bool { deleteImmediately && !isLibraryDeck }
    private var isLibraryDeck: Bool {
        if case .category(let category) = scope { return category.section == .photos }
        return false
    }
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
    @Environment(\.displayScale) private var displayScale

    private static let swipeDistance: CGFloat = 120

    private var current: FileItem? {
        showsSummary || decisions.count >= items.count ? nil : items[decisions.count]
    }

    private func items(_ decision: Decision) -> [FileItem] {
        cards(decision).map(\.item)
    }

    private func cards(_ decision: Decision) -> [DeckItem] {
        zip(cards, decisions).filter { $0.1 == decision }.map(\.0)
    }

    private var isEverything: Bool { scope == .everything }

    /// Names the group, so going on to the next one reads as a new deck.
    private var title: String {
        switch scope {
        case .everything: "Everything worth a look"
        case .category(let category): category.title
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            progress
            Group {
                if let item = current {
                    deck(item, card: cards[decisions.count])
                } else {
                    summary
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // A new group slides in from the right, like the next card.
            .id(scope)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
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
        // ⌫ as a shortcut, not a key press: the Delete key doesn't reliably arrive through onKeyPress on macOS.
        .background {
            Button("Undo", action: undo)
                .keyboardShortcut(.delete, modifiers: [])
                .hidden()
        }
        .quickLookPreview($previewURL)
        .onChange(of: current?.url, initial: true) { _, url in
            player?.pause()
            player = url.flatMap { Self.isPlayable($0) ? AVPlayer(url: $0) : nil }
            prefetchNext()
        }
        .onDisappear { player?.pause() }
    }

    private var header: some View {
        HStack {
            Button("Cancel") { dismiss() }
                .keyboardShortcut(.cancelAction)
            Spacer()
            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .contentTransition(.opacity)
                Text("\(min(decisions.count + 1, items.count)) / \(items.count)")
                    .font(Theme.mono(12.5))
                    .foregroundStyle(Theme.secondary)
                if !items(.trash).isEmpty {
                    Text("\(items(.trash).totalSize.formatted(.byteCount(style: .file))) to toss")
                        .font(Theme.mono(12.5))
                        .foregroundStyle(deletes ? Theme.danger : Theme.accent)
                        .contentTransition(.numericText())
                }
            }
            Spacer()
            Button("Finish") { showsSummary = true }
                .disabled(showsSummary || decisions.isEmpty)
                .help("Stop here and review what you decided. The rest stays as it is.")
        }
        .buttonStyle(.toss(.plain))
        .padding(12)
    }

    /// A hairline that fills as cards are decided.
    private var progress: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Rectangle().fill(Theme.border)
                Rectangle().fill(Theme.accent)
                    .frame(width: geometry.size.width * CGFloat(decisions.count) / CGFloat(max(items.count, 1)))
                    .animation(Motion.reduced ? nil : .snappy(duration: 0.25), value: decisions.count)
            }
        }
        .frame(height: 2)
    }

    // MARK: Deck

    private func deck(_ item: FileItem, card: DeckItem) -> some View {
        VStack(spacing: 20) {
            Card(item: item, origin: isEverything ? card : nil, player: player, offset: dragOffset)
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
                hint("←", isLibraryDeck ? "remove" : deletes ? "delete" : "trash"); hint("→", "keep"); hint("↓", "skip")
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
                : isLibraryDeck ? "Remove \(AppModel.count(trashing.count)) from Photos?"
                : deletes ? "Delete \(AppModel.count(trashing.count)) permanently?"
                : "Move \(AppModel.count(trashing.count)) to the Trash?")
                .font(.title2.weight(.semibold))
            Text(summaryDetail(trashing: trashing, keeping: keeping))
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)

            if isEverything { breakdown }

            HStack(spacing: 12) {
                Button("Back") { goBack() }
                    .buttonStyle(.toss)
                Button(trashing.isEmpty ? "Done" : isLibraryDeck ? "Remove from Photos" : deletes ? "Delete Permanently" : "Move to Trash") {
                    apply(trash: trashing, keep: keeping)
                }
                .buttonStyle(.toss(deletes && !trashing.isEmpty ? .danger : .primary))
                    .keyboardShortcut(.defaultAction)
            }
            .disabled(isApplying)
            .padding(.top, 8)

            if let next {
                // Going on applies these decisions first, like the button above.
                Button {
                    goOn(to: next, trash: trashing, keep: keeping)
                } label: {
                    HStack(spacing: 5) {
                        Text("Next: \(next.title) · \(AppModel.count(model.deckItems(for: .category(next)).count))")
                        Image(systemName: "arrow.right").font(.system(size: 10, weight: .bold))
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isApplying)
                .help(trashing.isEmpty && keeping.isEmpty
                    ? "Go on to \(next.title)"
                    : "Apply these decisions, then go on to \(next.title)")
                .padding(.top, 6)
            }
        }
        .padding(32)
    }

    /// The group to go on to from a single group's deck. A deck over everything has no next.
    private var next: CleanupCategory? {
        guard case .category(let category) = scope else { return nil }
        return model.nextReviewCategory(after: category)
    }

    /// Where the tossed items come from, so a mixed deck's result is easy to check.
    @ViewBuilder
    private var breakdown: some View {
        let tossed = cards(.trash)
        let categories = CleanupCategory.allCases.filter { category in tossed.contains { $0.category == category } }
        if !categories.isEmpty {
            VStack(spacing: 0) {
                ForEach(categories) { category in
                    let items = tossed.filter { $0.category == category }.map(\.item)
                    HStack(spacing: 10) {
                        Image(systemName: category.systemImage)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondary)
                            .frame(width: 16)
                        Text(category.title)
                        Text(AppModel.count(items.count))
                            .foregroundStyle(Theme.tertiary)
                        Spacer()
                        Text(items.totalSize.formatted(.byteCount(style: .file)))
                            .font(Theme.mono(12))
                            .foregroundStyle(Theme.secondary)
                    }
                    .font(.system(size: 12.5))
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    if category != categories.last {
                        Rectangle().fill(Theme.border).frame(height: 1)
                    }
                }
            }
            .frame(width: 340)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.border))
            .padding(.top, 4)
        }
    }

    private func hint(_ key: String, _ action: String) -> some View {
        HStack(spacing: 5) {
            Kbd(keys: key)
            Text(action).font(.system(size: 11.5)).foregroundStyle(Theme.secondary)
        }
    }

    private func summaryDetail(trashing: [FileItem], keeping: [FileItem]) -> String {
        var lines: [String] = []
        if !trashing.isEmpty && isLibraryDeck {
            lines.append("Photos asks to confirm, then keeps them in Recently Deleted for 30 days.")
        } else if !trashing.isEmpty {
            lines.append(deletes
                ? "This frees \(trashing.totalSize.formatted(.byteCount(style: .file))). You can't undo this."
                : "\(trashing.totalSize.formatted(.byteCount(style: .file))) to free once you empty the Trash. You can undo this.")
        }
        if !keeping.isEmpty {
            lines.append("\(AppModel.count(keeping.count)) kept won't be suggested again.")
        }
        let unseen = items.count - decisions.count + items(.skip).count
        if unseen > 0 && decisions.count < items.count {
            lines.append("The other \(AppModel.count(unseen)) stay as they are.")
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
        let url = previewURL == nil ? current?.url : nil
        Task { previewURL = await AppModel.previewable(url) }
    }

    private func apply(trash: [FileItem], keep: [FileItem]) {
        isApplying = true
        Task {
            await model.applyReview(trash: trash, keep: keep)
            dismiss()
        }
    }

    /// Applies these decisions, then deals the next group's cards in this same sheet.
    private func goOn(to next: CleanupCategory, trash: [FileItem], keep: [FileItem]) {
        isApplying = true
        Task {
            if !trash.isEmpty || !keep.isEmpty {
                await model.applyReview(trash: trash, keep: keep)
            }
            let nextCards = model.deckItems(for: .category(next))
            guard !nextCards.isEmpty else { return dismiss() }
            model.select(next)
            Motion.animate(.snappy(duration: 0.35)) {
                scope = .category(next)
                cards = nextCards
                decisions = []
                showsSummary = false
                dragOffset = .zero
            }
            isApplying = false
            isFocused = true
        }
    }

    /// Loads the next card's picture while this one is up, so it's ready when it slides in.
    private func prefetchNext() {
        let index = decisions.count + 1
        guard index < cards.count else { return }
        let url = cards[index].item.url, scale = displayScale
        Task { _ = await ThumbnailCache.shared.image(for: url, size: 360, scale: scale) }
    }
}

private struct Card: View {
    let item: FileItem
    /// Where the item was found; shown when the deck mixes categories.
    let origin: DeckItem?
    let player: AVPlayer?
    let offset: CGSize

    var body: some View {
        VStack(spacing: 12) {
            if let origin {
                HStack(spacing: 6) {
                    Image(systemName: origin.category.systemImage)
                    Text(origin.category.title).fontWeight(.semibold)
                    Text("·").foregroundStyle(Theme.tertiary)
                    Text(origin.group).foregroundStyle(Theme.secondary)
                }
                .font(.system(size: 11.5))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Theme.raised, in: Capsule())
            }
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
        .shadow(color: Theme.shadow, radius: 20, y: 8)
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
