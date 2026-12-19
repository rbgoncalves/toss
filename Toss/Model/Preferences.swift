import AppKit

/// What can be changed in Settings. Stored in UserDefaults, so `@AppStorage` and the model read the same values.
enum Preferences {
    enum Key {
        static let deleteImmediately = "deleteImmediately"
        static let staleDays = "staleDays"
        static let inactiveDays = "inactiveDays"
        /// Also settable at launch with `-TossLargeFileMB 20`, which the demo uses.
        static let largeFileMB = "TossLargeFileMB"
        static let freedBytes = "freedBytes"
        static let hasSeenWelcome = "hasSeenWelcome"
        static let appearance = "appearance"
    }

    /// Follow macOS, or always use one look.
    enum Appearance: String, CaseIterable {
        case system, light, dark

        var title: String {
            switch self {
            case .system: "Match System"
            case .light: "Light"
            case .dark: "Dark"
            }
        }

        /// Sets every window's look at once, including Settings, alerts and the About panel.
        func apply() {
            NSApp.appearance = switch self {
            case .system: nil
            case .light: NSAppearance(named: .aqua)
            case .dark: NSAppearance(named: .darkAqua)
            }
        }
    }

    static let defaultStaleDays = 30
    static let defaultInactiveDays = 90
    static let defaultLargeFileMB = 200

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Key.deleteImmediately: false,
            Key.staleDays: defaultStaleDays,
            Key.inactiveDays: defaultInactiveDays,
            Key.largeFileMB: defaultLargeFileMB,
        ])
    }

    /// Off by default: files go to the Trash, where they can be put back.
    static var deleteImmediately: Bool { UserDefaults.standard.bool(forKey: Key.deleteImmediately) }
    static var staleDays: Int { UserDefaults.standard.integer(forKey: Key.staleDays) }
    static var inactiveDays: Int { UserDefaults.standard.integer(forKey: Key.inactiveDays) }
    static var largeFileMB: Int { UserDefaults.standard.integer(forKey: Key.largeFileMB) }

    /// Space freed by deleting through Toss, over all time.
    static var freedBytes: Int64 {
        get { Int64(UserDefaults.standard.double(forKey: Key.freedBytes)) }
        set { UserDefaults.standard.set(Double(newValue), forKey: Key.freedBytes) }
    }
}
