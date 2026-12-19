import Foundation

/// Tool caches with known locations, plus dependencies and build output in projects nobody touched lately,
/// in four groups: build output, package caches, dependencies, and things worth checking first.
public struct DevCacheRule: Rule {
    public let category = CleanupCategory.devCaches

    /// Findings are grouped by what happens after removal, not by tool, so the list stays short.
    enum Group: String, Sendable, CaseIterable {
        /// Rebuilt automatically, by Xcode or the build tool.
        case build
        /// Downloaded again when a project needs it.
        case packages
        /// Reinstalled by the project's package manager.
        case dependencies
        /// Could matter: each item says why.
        case review

        var title: String {
            switch self {
            case .build: "Build output"
            case .packages: "Package caches"
            case .dependencies: "Dependencies in inactive projects"
            case .review: "Worth checking first"
            }
        }

        func reason(inactiveFor period: String) -> String {
            switch self {
            case .build: "Rebuilt on the next build. Project build folders are listed after \(period) without changes."
            case .packages: "Downloaded packages and tools. Fetched again when a project needs them."
            case .dependencies: "Untouched for over \(period). Run your package manager's install to get them back."
            case .review: "Each of these can matter. Read the note on each one."
            }
        }

        var confidence: Confidence { self == .review ? .review : .safe }
    }

    struct KnownLocation: Sendable {
        var id: String
        /// Relative to the home folder.
        var path: String
        var title: String
        var group: Group
        /// For items worth checking: why.
        var note: String? = nil
    }

    static let knownLocations: [KnownLocation] = [
        .init(id: "derivedData", path: "Library/Developer/Xcode/DerivedData", title: "Xcode DerivedData",
              group: .build),
        .init(id: "simulatorCaches", path: "Library/Developer/CoreSimulator/Caches", title: "Simulator caches",
              group: .build),
        .init(id: "deviceSupport", path: "Library/Developer/Xcode/iOS DeviceSupport", title: "iOS device support files",
              group: .review, note: "Downloaded again when you connect a device."),
        .init(id: "xcodeArchives", path: "Library/Developer/Xcode/Archives", title: "Xcode archives",
              group: .review, note: "Needed to read crash reports from builds you shipped."),
        .init(id: "homebrew", path: "Library/Caches/Homebrew", title: "Homebrew cache",
              group: .packages),
        .init(id: "pip", path: "Library/Caches/pip", title: "pip cache",
              group: .packages),
        .init(id: "npm", path: ".npm/_cacache", title: "npm cache",
              group: .packages),
        .init(id: "yarn", path: "Library/Caches/Yarn", title: "Yarn cache",
              group: .packages),
        .init(id: "cocoapods", path: "Library/Caches/CocoaPods", title: "CocoaPods cache",
              group: .packages),
        .init(id: "gradle", path: ".gradle/caches", title: "Gradle caches",
              group: .packages),
        .init(id: "goBuild", path: "Library/Caches/go-build", title: "Go build cache",
              group: .build),

        // Apple platforms
        .init(id: "watchDeviceSupport", path: "Library/Developer/Xcode/watchOS DeviceSupport", title: "watchOS device support files",
              group: .review, note: "Downloaded again when you connect a device."),
        .init(id: "tvDeviceSupport", path: "Library/Developer/Xcode/tvOS DeviceSupport", title: "tvOS device support files",
              group: .review, note: "Downloaded again when you connect a device."),
        .init(id: "swiftUIPreviews", path: "Library/Developer/Xcode/UserData/Previews", title: "SwiftUI preview data",
              group: .build),
        .init(id: "swiftpm", path: "Library/Caches/org.swift.swiftpm", title: "Swift Package Manager cache",
              group: .packages),
        .init(id: "carthage", path: "Library/Caches/org.carthage.CarthageKit", title: "Carthage cache",
              group: .packages),

        // JavaScript
        .init(id: "pnpm", path: "Library/pnpm/store", title: "pnpm store",
              group: .packages),
        .init(id: "bun", path: ".bun/install/cache", title: "Bun cache",
              group: .packages),
        .init(id: "playwright", path: "Library/Caches/ms-playwright", title: "Playwright browsers",
              group: .packages),
        .init(id: "puppeteer", path: ".cache/puppeteer", title: "Puppeteer browsers",
              group: .packages),
        .init(id: "cypress", path: "Library/Caches/Cypress", title: "Cypress binaries",
              group: .packages),
        .init(id: "electron", path: "Library/Caches/electron", title: "Electron downloads",
              group: .packages),
        .init(id: "nodeGyp", path: "Library/Caches/node-gyp", title: "node-gyp headers",
              group: .packages),
        .init(id: "deno", path: "Library/Caches/deno", title: "Deno cache",
              group: .packages),

        // Python
        .init(id: "uv", path: ".cache/uv", title: "uv cache",
              group: .packages),
        .init(id: "poetry", path: "Library/Caches/pypoetry", title: "Poetry cache",
              group: .packages),

        // Rust, Go, JVM, Dart
        .init(id: "cargo", path: ".cargo/registry", title: "Cargo registry",
              group: .packages),
        .init(id: "goModules", path: "go/pkg/mod", title: "Go module cache",
              group: .packages),
        .init(id: "gradleWrapper", path: ".gradle/wrapper/dists", title: "Gradle distributions",
              group: .packages),
        .init(id: "maven", path: ".m2/repository", title: "Maven repository",
              group: .review, note: "Downloaded dependencies, plus anything you installed locally with mvn install."),
        .init(id: "androidCache", path: ".android/cache", title: "Android SDK cache",
              group: .packages),
        .init(id: "pub", path: ".pub-cache", title: "Dart and Flutter packages",
              group: .packages),

        // Editors
        .init(id: "jetbrains", path: "Library/Caches/JetBrains", title: "JetBrains IDE caches",
              group: .build),
    ]

    public init() {}

    public func run(in context: ScanContext) async throws -> [Finding] {
        var items: [Group: [FileItem]] = [:]

        for location in Self.knownLocations {
            let url = context.home.appending(path: location.path, directoryHint: .isDirectory)
            guard FS.isDirectory(url) else { continue }
            let size = FS.allocatedSize(of: url)
            guard size > 0 else { continue }
            let detail = [location.note, "~/\(location.path)"].compactMap { $0 }.joined(separator: " · ")
            items[location.group, default: []].append(FileItem(url: url, size: size, detail: detail, title: location.title))
        }
        for (group, found) in inactiveProjectItems(in: context) {
            items[group, default: []] += found
        }

        let period = Describe.period(context.inactiveAfter)
        return Group.allCases.compactMap { group in
            guard let found = items[group], !found.isEmpty else { return nil }
            return Finding(
                id: "devCaches.\(group.rawValue)",
                category: category,
                title: group.title,
                reason: group.reason(inactiveFor: period),
                confidence: group.confidence,
                items: found.sorted { $0.size > $1.size }
            )
        }
    }

    // MARK: Dependencies in inactive projects

    enum DependencyKind: Equatable, Sendable {
        case nodeModules
        case pythonEnvironment
        /// Build output a tool regenerates, such as Rust's `target`. The payload names the tool.
        case buildOutput(String)
    }

    /// Build output folders, recognized by the manifest next to them so an unrelated `build` folder is never matched.
    static let buildOutputs: [(folder: String, manifests: [String], tool: String)] = [
        ("target", ["Cargo.toml"], "Rust"),
        (".build", ["Package.swift"], "Swift"),
        ("build", ["build.gradle", "build.gradle.kts"], "Gradle"),
        (".gradle", ["build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts"], "Gradle"),
        (".next", ["next.config.js", "next.config.mjs", "next.config.ts"], "Next.js"),
        (".dart_tool", ["pubspec.yaml"], "Dart"),
    ]

    static func buildOutputTool(for folder: URL) -> String? {
        let name = folder.lastPathComponent
        let project = folder.deletingLastPathComponent()
        return buildOutputs.first { output in
            output.folder == name && output.manifests.contains { FS.exists(project.appending(path: $0)) }
        }?.tool
    }

    /// Files whose change means someone worked on the project.
    static let activityMarkers = [
        "package.json", "package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lockb",
        "requirements.txt", "pyproject.toml", "poetry.lock", "uv.lock", "Pipfile.lock",
        "Cargo.toml", "Cargo.lock", "Package.swift", "Package.resolved",
        "build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts",
        "next.config.js", "next.config.mjs", "next.config.ts", "pubspec.yaml", "pubspec.lock",
        ".git/index", ".git/HEAD",
    ]

    /// Folders that are never project roots or are too costly to walk.
    static let skippedFolders: Set<String> = ["Library", "Pods", "DerivedData", "build", "dist", "target", "vendor"]

    /// `node_modules`, virtualenvs and build output in projects nobody touched lately, by group.
    func inactiveProjectItems(in context: ScanContext) -> [Group: [FileItem]] {
        var items: [Group: [FileItem]] = [:]

        for (folder, kind) in Self.dependencyFolders(in: context.projectRoots) {
            let project = folder.deletingLastPathComponent()
            guard let lastActive = Self.lastActivity(of: project),
                  context.now.timeIntervalSince(lastActive) > context.inactiveAfter
            else { continue }

            let since = "last active \(Describe.relative(lastActive, to: context.now))"
            let (group, detail): (Group, String) = switch kind {
            case .nodeModules: (.dependencies, "\(project.lastPathComponent) · \(since)")
            case .buildOutput(let tool): (.build, "\(project.lastPathComponent) · \(tool) · \(since)")
            case .pythonEnvironment: (.review, "Python environment: check that its dependencies are pinned · \(project.lastPathComponent) · \(since)")
            }
            items[group, default: []].append(FileItem(url: folder, size: FS.allocatedSize(of: folder), detail: detail))
        }
        return items
    }

    static func dependencyFolders(in roots: [URL], maxDepth: Int = 5) -> [(URL, DependencyKind)] {
        var found: [(URL, DependencyKind)] = []

        func walk(_ folder: URL, depth: Int) {
            guard let children = try? FS.children(of: folder) else { return }
            for child in children where FS.isDirectory(child) && !FS.isSymbolicLink(child) {
                let name = child.lastPathComponent
                if name == "node_modules" {
                    found.append((child, .nodeModules))
                } else if FS.exists(child.appending(path: "pyvenv.cfg")) {
                    found.append((child, .pythonEnvironment))
                } else if let tool = buildOutputTool(for: child) {
                    found.append((child, .buildOutput(tool)))
                } else if depth < maxDepth,
                          !name.hasPrefix("."),
                          !skippedFolders.contains(name),
                          !FS.isPackage(child)
                {
                    walk(child, depth: depth + 1)
                }
            }
        }

        for root in roots { walk(root, depth: 1) }
        return found
    }

    /// Latest change to the project's manifests, lockfiles or git state.
    static func lastActivity(of project: URL) -> Date? {
        activityMarkers
            .compactMap { FS.modificationDate(project.appending(path: $0)) }
            .max()
    }
}
