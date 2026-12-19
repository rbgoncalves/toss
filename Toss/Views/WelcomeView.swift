import AppKit
import SwiftUI

/// Shown once, on first launch: what Toss looks at, and that nothing leaves the Mac.
struct WelcomeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasLanded = false

    var body: some View {
        VStack(spacing: 0) {
            hero
                .padding(.top, 36)
                .padding(.bottom, 22)

            VStack(spacing: 6) {
                Text("Welcome to Toss")
                    .font(.system(size: 24, weight: .semibold))
                Text("Clear out what your Mac collects over time.")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(.bottom, 28)

            VStack(alignment: .leading, spacing: 18) {
                point("folder", "Looks in the usual places",
                      "Downloads, Desktop, Documents, Pictures, Movies, developer caches and the Trash.")
                point("lock", "Stays on your Mac", "No account, no uploads. Toss only reads names, sizes and dates.")
                point("hand.raised", "You decide", "Nothing is selected for you, and files go to the Trash first.")
            }
            .padding(.horizontal, 40)
            .padding(.bottom, 30)

            VStack(spacing: 12) {
                Button { dismiss() } label: {
                    Text("Get Started").frame(maxWidth: .infinity)
                }
                .buttonStyle(.toss(.primary))
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)

                Button("Allow Full Disk Access for complete results") { PrivacySettings.openFullDiskAccess() }
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.tertiary)
                    .pointerStyle(.link)
                    .help("Opens Privacy & Security in System Settings. Toss works without it, with fewer results.")
            }
            .padding(.horizontal, 40)
            .padding(.bottom, 28)
        }
        .frame(width: 440)
        .background(Theme.background)
        .foregroundStyle(Theme.text)
        .onAppear {
            if reduceMotion { hasLanded = true } else {
                withAnimation(.spring(duration: 0.7, bounce: 0.35).delay(0.1)) { hasLanded = true }
            }
        }
    }

    /// The app icon, tossed in from the left, over a soft green glow like the icon's trail.
    private var hero: some View {
        ZStack {
            Ellipse()
                .fill(RadialGradient(colors: [Theme.accent.opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: 110))
                .frame(width: 260, height: 150)
                .blur(radius: 8)
                .opacity(hasLanded ? 1 : 0)
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 104, height: 104)
                .shadow(color: .black.opacity(0.5), radius: 18, y: 10)
                .rotationEffect(.degrees(hasLanded ? 0 : -25))
                .offset(x: hasLanded ? 0 : -70, y: hasLanded ? 0 : -24)
                .scaleEffect(hasLanded ? 1 : 0.8)
                .opacity(hasLanded ? 1 : 0)
        }
        .frame(height: 120)
        .accessibilityHidden(true)
    }

    private func point(_ systemImage: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 30, height: 30)
                .background(Theme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13.5, weight: .semibold))
                Text(text)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
