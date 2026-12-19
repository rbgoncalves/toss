import AppKit
import TossCore
import SwiftUI

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(Preferences.Key.freedBytes) private var freedBytes = 0.0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            summary
                .padding(.horizontal, 18)
                .padding(.top, 52)
                .padding(.bottom, 14)

            ForEach(CleanupCategory.Section.allCases.filter { $0 != .trash }, id: \.self) { section in
                Text(section.rawValue.uppercased())
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(Theme.tertiary)
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                    .padding(.bottom, 4)
                // The Photos library is a row that asks first, until the person connects it.
                if section == .photos && model.libraryAccess != .connected {
                    ConnectLibraryRow()
                } else {
                    ForEach(CleanupCategory.allCases.filter { $0.section == section }) { category in
                        SidebarRow(category: category)
                    }
                }
            }

            // The Trash only shows up when there's something in it (or Toss may not look).
            if showsTrash {
                Rectangle().fill(Theme.border).frame(height: 1)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                SidebarRow(category: .trash)
            }

            Spacer()
            footer
        }
        .background(Theme.sidebar)
    }

    /// The total, and how much of it can go without a second thought. The groups tell the rest.
    private var summary: some View {
        let safe = model.safeSize, review = model.reviewSize

        return VStack(alignment: .leading, spacing: 6) {
            Text((safe + review).formatted(.byteCount(style: .file)))
                .font(Theme.mono(22, weight: .semibold))
                .contentTransition(.numericText())
            HStack(spacing: 6) {
                Circle().fill(Theme.accent).frame(width: 6, height: 6)
                Text("\(safe.formatted(.byteCount(style: .file))) safe to remove")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.secondary)
                    .contentTransition(.numericText())
            }
            .opacity(safe > 0 ? 1 : 0)
        }
        .help("Safe: redundant or rebuildable. The rest is probably clutter, but worth a look first. The Trash isn't counted.")
    }

    private var showsTrash: Bool {
        model.size(of: .trash) > 0 || model.permissionIssue(in: .trash) != nil
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if freedBytes > 0 {
                Text("Freed \(Int64(freedBytes).formatted(.byteCount(style: .file))) with Toss")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiary)
            }
            if let demoHome = model.demoHome {
                Label("Demo · \(demoHome.lastPathComponent)", systemImage: "testtube.2")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .help("Scanning a stand-in home folder: \(demoHome.path)")
            }
            Button {
                Task { await model.scan() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .symbolEffect(.rotate, options: .repeat(.continuous), isActive: model.isScanning && !reduceMotion)
                    Text(model.isScanning ? "Scanning" : "Rescan")
                }
            }
            .buttonStyle(.toss(.plain))
            .help("Scan again (⌘R)")
            .disabled(model.isScanning)
        }
        .padding(14)
    }
}

private struct SidebarRow: View {
    let category: CleanupCategory
    @Environment(AppModel.self) private var model
    @State private var isHovered = false

    private var isSelected: Bool { model.selectedCategory == category }
    /// ⌘1 to ⌘9 for the first nine rows.
    private var shortcut: KeyEquivalent? {
        let number = (CleanupCategory.allCases.firstIndex(of: category) ?? 9) + 1
        return number <= 9 ? KeyEquivalent(Character(String(number))) : nil
    }

    var body: some View {
        Button {
            model.select(category)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: category.systemImage)
                    .font(.system(size: 12.5))
                    .frame(width: 16)
                    .foregroundStyle(isSelected ? Theme.accent : Theme.secondary)
                Text(category.title)
                    .font(.system(size: 13))
                    .foregroundStyle(isSelected ? Theme.text : Theme.secondary)
                Spacer(minLength: 6)
                trailing
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(isSelected ? Theme.raised : isHovered ? Theme.surface : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(shortcut.map { KeyboardShortcut($0, modifiers: .command) })
        .onHover { isHovered = $0 }
        .padding(.horizontal, 8)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var trailing: some View {
        if model.isPending(category) && model.size(of: category) == 0 && model.permissionIssue(in: category) == nil {
            // First scan: nothing to show yet.
            ProgressView().controlSize(.mini)
        } else if model.permissionIssue(in: category) != nil {
            Image(systemName: "lock").font(.system(size: 11)).foregroundStyle(Theme.tertiary)
        } else if model.size(of: category) > 0 {
            Text(model.size(of: category).formatted(.byteCount(style: .file)))
                .font(Theme.mono(11))
                .foregroundStyle(Theme.tertiary)
                .contentTransition(.numericText())
                // Still the previous result while this group is being rescanned.
                .opacity(model.isPending(category) ? 0.45 : 1)
        }
    }
}

/// Stands in for the Photos library rows until the person lets Toss look.
private struct ConnectLibraryRow: View {
    @Environment(AppModel.self) private var model
    @State private var isHovered = false
    @State private var isConnecting = false

    private var isDenied: Bool { model.libraryAccess == .denied }

    var body: some View {
        Button {
            if isDenied { return PrivacySettings.openPhotos() }
            isConnecting = true
            Task {
                await model.connectPhotoLibrary()
                isConnecting = false
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isDenied ? "lock" : "plus.circle")
                    .font(.system(size: 12.5))
                    .frame(width: 16)
                    .foregroundStyle(Theme.secondary)
                Text(isDenied ? "Allow in Settings" : "Connect")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
                Spacer(minLength: 6)
                if isConnecting { ProgressView().controlSize(.mini) }
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(isHovered ? Theme.surface : .clear, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isConnecting)
        .onHover { isHovered = $0 }
        .padding(.horizontal, 8)
        .help(isDenied
            ? "Toss isn't allowed to look in Photos. Turn it on in Privacy & Security › Photos."
            : "Look for old screenshots, similar shots and large videos. Nothing leaves your Mac, and Photos confirms before anything is removed.")
    }
}

enum PrivacySettings {
    static func openFullDiskAccess() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
    }

    static func openPhotos() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")!)
    }
}
