import AppKit
import SwiftUI

/// Toss's own look, light and dark. Every color and the few reusable controls live here.
/// Each color has a light and a dark value and follows the window's appearance.
enum Theme {
    static let background = Color(light: 0xFAFAFA, dark: 0x0B0B0D)
    static let sidebar = Color(light: 0xF3F3F5, dark: 0x101013)
    static let surface = Color(light: 0xFFFFFF, dark: 0x151518)
    static let raised = Color(light: 0xEFEFF2, dark: 0x1C1C21)
    static let border = Color(light: 0x000000, 0.09, dark: 0xFFFFFF, 0.07)
    /// The edge of floating things, like the selection bar.
    static let edge = Color(light: 0x000000, 0.12, dark: 0xFFFFFF, 0.1)
    /// Rows under the pointer.
    static let hover = Color(light: 0x000000, 0.035, dark: 0xFFFFFF, 0.03)
    static let shadow = Color(light: 0x000000, 0.14, dark: 0x000000, 0.5)

    static let text = Color(light: 0x18181B, dark: 0xEDEDEF)
    static let secondary = Color(light: 0x52525B, dark: 0xA1A1AA)
    // At least 4.5:1 on the background and on cards (WCAG AA), since reasons and details use it.
    static let tertiary = Color(light: 0x6E6E78, dark: 0x80808B)

    /// Selection.
    static let accent = Color(light: 0x16A34A, dark: 0x4ADE80)
    static let danger = Color(light: 0xDC2626, dark: 0xF87171)

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

extension Color {
    /// A color with one value for light windows and one for dark ones.
    init(light: UInt32, _ lightAlpha: CGFloat = 1, dark: UInt32, _ darkAlpha: CGFloat = 1) {
        self.init(nsColor: Self.dynamic(light: light, lightAlpha, dark: dark, darkAlpha))
    }

    /// SwiftUI resolves colors on its render thread while animating, so the closure must not be tied
    /// to the main actor (the project's default): it would trap there. It only captures plain values.
    private nonisolated static func dynamic(light: UInt32, _ lightAlpha: CGFloat, dark: UInt32, _ darkAlpha: CGFloat) -> NSColor {
        NSColor(name: nil) { @Sendable appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(hex: dark, alpha: darkAlpha)
                : NSColor(hex: light, alpha: lightAlpha)
        }
    }

    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

extension NSColor {
    nonisolated convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

/// A round check mark: empty, ticked, or a dash when only some of a group is ticked.
struct CheckMark: View {
    enum State { case on, off, mixed }
    let state: State

    var body: some View {
        ZStack {
            if state == .off {
                Circle().strokeBorder(Theme.tertiary, lineWidth: 1.5)
            } else {
                Circle().fill(Theme.accent)
                Image(systemName: state == .on ? "checkmark" : "minus")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(Theme.background)
            }
        }
        .frame(width: 18, height: 18)
        .animation(.snappy(duration: 0.15), value: state)
    }
}

/// A keyboard shortcut hint, e.g. ⌘⌫.
struct Kbd: View {
    let keys: String
    var dark = false

    var body: some View {
        Text(keys)
            .font(Theme.mono(10.5, weight: .medium))
            .foregroundStyle(dark ? Theme.background.opacity(0.6) : Theme.tertiary)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .background(dark ? Theme.background.opacity(0.12) : Theme.hover, in: RoundedRectangle(cornerRadius: 4))
    }
}

struct TossButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, plain, danger }
    var kind: Kind = .secondary

    func makeBody(configuration: Configuration) -> some View {
        StyledButton(kind: kind, configuration: configuration)
    }

    private struct StyledButton: View {
        let kind: Kind
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.controlSize) private var controlSize
        @State private var isHovered = false

        private var isLarge: Bool { controlSize == .large || controlSize == .extraLarge }

        var body: some View {
            configuration.label
                .font(.system(size: isLarge ? 13.5 : 12.5, weight: isLarge ? .semibold : .medium))
                .foregroundStyle(kind == .primary || kind == .danger ? Theme.background : Theme.text)
                .padding(.horizontal, kind == .plain ? 8 : 12)
                .frame(height: isLarge ? 38 : 28)
                .background(background, in: RoundedRectangle(cornerRadius: isLarge ? 9 : 7))
                .overlay {
                    if kind == .secondary {
                        RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.border)
                    }
                }
                .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.35)
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
        }

        private var background: Color {
            switch kind {
            case .primary: isHovered ? Theme.text.opacity(0.88) : Theme.text
            case .secondary: isHovered ? Theme.raised : Theme.surface
            case .plain: isHovered ? Theme.raised : .clear
            case .danger: isHovered ? Theme.danger.opacity(0.88) : Theme.danger
            }
        }
    }
}

extension ButtonStyle where Self == TossButtonStyle {
    static var toss: TossButtonStyle { TossButtonStyle() }
    static func toss(_ kind: TossButtonStyle.Kind) -> TossButtonStyle { TossButtonStyle(kind: kind) }
}
