import SwiftUI

/// Toss's own dark look. Every color and the few reusable controls live here.
enum Theme {
    static let background = Color(hex: 0x0B0B0D)
    static let sidebar = Color(hex: 0x101013)
    static let surface = Color(hex: 0x151518)
    static let raised = Color(hex: 0x1C1C21)
    static let border = Color.white.opacity(0.07)

    static let text = Color(hex: 0xEDEDEF)
    static let secondary = Color(hex: 0xA1A1AA)
    // At least 4.5:1 on the background and on cards (WCAG AA), since reasons and details use it.
    static let tertiary = Color(hex: 0x80808B)

    /// Selection.
    static let accent = Color(hex: 0x4ADE80)
    static let danger = Color(hex: 0xF87171)

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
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
            .background(dark ? Color.black.opacity(0.08) : Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 4))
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
