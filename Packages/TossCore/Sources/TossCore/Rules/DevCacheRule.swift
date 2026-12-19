import Foundation

/// Tool caches with known locations, plus dependencies and build output in projects nobody touched lately.
public struct DevCacheRule: Rule {
    public let category = CleanupCategory.devCaches

    struct KnownLocation: Sendable {
        var id: String
        /// Relative to the home folder.
        var path: String
        var title: String
        var reason: String
        var confidence: Confidence
    }

    static let knownLocations: [KnownLocation] = [
        .init(id: "derivedData", path: "Library/Developer/Xcode/DerivedData", title: "Xcode DerivedData",
              reason: "Build output. Xcode rebuilds it on the next build.", confidence: .safe),
        .init(id: "simulatorCaches", path: "Library/Developer/CoreSimulator/Caches", title: "Simulator caches",
              reason: "Recreated by the Simulator when needed.", confidence: .safe),
        .init(id: "deviceSupport", path: "Library/Developer/Xcode/iOS DeviceSupport", title: "iOS device support files",
              reason: "Downloaded again when you connect a device.", confidence: .review),
        .init(id: "xcodeArchives", path: "Library/Developer/Xcode/Archives", title: "Xcode archives",
              reason: "Needed to read crash reports from builds you shipped.", confidence: .review),
        .init(id: "homebrew", path: "Library/Caches/Homebrew", title: "Homebrew cache",
              reason: "Old downloads. Homebrew fetches them again when needed.", confidence: .safe),
        .init(id: "pip", path: "Library/Caches/pip", title: "pip cache",
              reason: "Downloaded packages. pip fetches them again when needed.", confidence: .safe),
        .init(id: "npm", path: ".npm/_cacache", title: "npm cache",
              reason: "Downloaded packages. npm fetches them again when needed.", confidence: .safe),
        .init(id: "yarn", path: "Library/Caches/Yarn", title: "Yarn cache",
              reason: "Downloaded packages. Yarn fetches them again when needed.", confidence: .safe),
        .init(id: "cocoapods", path: "Library/Caches/CocoaPods", title: "CocoaPods cache",
              reason: "Downloaded pods. Fetched again on the next install.", confidence: .safe),
        .init(id: "gradle", path: ".gradle/caches", title: "Gradle caches",
              reason: "Downloaded dependencies. Gradle fetches them again when needed.", confidence: .safe),
        .init(id: "goBuild", path: "Library/Caches/go-build", title: "Go build cache",
              reason: "Build output. Go rebuilds it when needed.", confidence: .safe),

        // Apple platforms
        .init(id: "watchDeviceSupport", path: "Library/Developer/Xcode/watchOS DeviceSupport", title: "watchOS device support files",
              reason: "Downloaded again when you connect a device.", confidence: .review),
        .init(id: "tvDeviceSupport", path: "Library/Developer/Xcode/tvOS DeviceSupport", title: "tvOS device support files",
              reason: "Downloaded again when you connect a device.", confidence: .review),
        .init(id: "swiftUIPreviews", path: "Library/Developer/Xcode/UserData/Previews", title: "SwiftUI preview data",
              reason: "Recreated the next time a preview runs.", confidence: .safe),
        .init(id: "swiftpm", path: "Library/Caches/org.swift.swiftpm", title: "Swift Package Manager cache",
              reason: "Downloaded packages. Fetched again on the next resolve.", confidence: .safe),
        .init(id: "carthage", path: "Library/Caches/org.carthage.CarthageKit", title: "Carthage cache",
              reason: "Downloaded dependencies. Fetched again on the next bootstrap.", confidence: .safe),

        // JavaScript
        .init(id: "pnpm", path: "Library/pnpm/store", title: "pnpm store",
              reason: "Downloaded packages. pnpm fetches them again when needed.", confidence: .safe),
        .init(id: "bun", path: ".bun/install/cache", title: "Bun cache",
              reason: "Downloaded packages. Bun fetches them again when needed.", confidence: .safe),
        .init(id: "playwright", path: "Library/Caches/ms-playwright", title: "Playwright browsers",
              reason: "Test browsers. Run playwright install to get them back.", confidence: .safe),
        .init(id: "puppeteer", path: ".cache/puppeteer", title: "Puppeteer browsers",
              reason: "Test browsers. Downloaded again on the next install.", confidence: .safe),
        .init(id: "cypress", path: "Library/Caches/Cypress", title: "Cypress binaries",
              reason: "Downloaded again on the next install.", confidence: .safe),
        .init(id: "electron", path: "Library/Caches/electron", title: "Electron downloads",
              reason: "Downloaded again when a project needs them.", confidence: .safe),
        .init(id: "nodeGyp", path: "Library/Caches/node-gyp", title: "node-gyp headers",
              reason: "Downloaded again when a native module builds.", confidence: .safe),
        .init(id: "deno", path: "Library/Caches/deno", title: "Deno cache",
              reason: "Downloaded modules. Deno fetches them again when needed.", confidence: .safe),

        // Python
        .init(id: "uv", path: ".cache/uv", title: "uv cache",
              reason: "Downloaded packages. uv fetches them again when needed.", confidence: .safe),
        .init(id: "poetry", path: "Library/Caches/pypoetry", title: "Poetry cache",
              reason: "Downloaded packages. Poetry fetches them again when needed.", confidence: .safe),

        // Rust, Go, JVM, Dart
        .init(id: "cargo", path: ".cargo/registry", title: "Cargo registry",
              reason: "Downloaded crates. Cargo fetches them again when needed.", confidence: .safe),
        .init(id: "goModules", path: "go/pkg/mod", title: "Go module cache",
              reason: "Downloaded modules. Go fetches them again when needed.", confidence: .safe),
        .init(id: "gradleWrapper", path: ".gradle/wrapper/dists", title: "Gradle distributions",
              reason: "Old Gradle versions. The wrapper downloads the one a project needs.", confidence: .safe),
        .init(id: "maven", path: ".m2/repository", title: "Maven repository",
              reason: "Downloaded dependencies, plus anything you installed locally with mvn install.", confidence: .review),
        .init(id: "androidCache", path: ".android/cache", title: "Android SDK cache",
              reason: "Downloaded again when needed.", confidence: .safe),
        .init(id: "pub", path: ".pub-cache", title: "Dart and Flutter packages",
              reason: "Downloaded packages. Fetched again on the next pub get.", confidence: .safe),

        // Editors
        .init(id: "jetbrains", path: "Library/Caches/JetBrains", title: "JetBrains IDE caches",
              reason: "Indexes and caches. Rebuilt when you open a project.", confidence: .safe),
    ]

    public init() {}

    public func run(in context: ScanContext) async throws -> [Finding] {
        var findings: [Finding] = []

        for location in Self.knownLocations {
            let url = context.home.appending(path: location.path, directoryHint: .isDirectory)
            guard FS.isDirectory(url) else { continue }
            let size = FS.allocatedSize(of: url)
            guard size > 0 else { continue }
            findings.append(Finding(
                id: "devCaches.\(location.id)",
                category: category,
                title: location.title,
                reason: location.reason,
                confidence: location.confidence,
                items: [FileItem(url: url, size: size, detail: "~/\(location.path)")]
            ))
        }

        findings += inactiveDependencyFindings(in: context)
        return findings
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

    func inactiveDependencyFindings(in context: ScanContext) -> [Finding] {
        var nodeModules: [FileItem] = []
        var environments: [FileItem] = []
        var buildOutput: [FileItem] = []

        for (folder, kind) in Self.dependencyFolders(in: context.projectRoots) {
            let project = folder.deletingLastPathComponent()
            guard let lastActive = Self.lastActivity(of: project),
                  context.now.timeIntervalSince(lastActive) > context.inactiveAfter
            else { continue }

            var detail = "\(project.lastPathComponent) · last active \(Describe.relative(lastActive, to: context.now))"
            if case .buildOutput(let tool) = kind { detail = "\(project.lastPathComponent) · \(tool) · last active \(Describe.relative(lastActive, to: context.now))" }
            let item = FileItem(url: folder, size: FS.allocatedSize(of: folder), detail: detail)
            switch kind {
            case .nodeModules: nodeModules.append(item)
            case .pythonEnvironment: environments.append(item)
            case .buildOutput: buildOutput.append(item)
            }
        }

        return [
            Finding(
                id: "devCaches.nodeModules",
                category: category,
                title: "node_modules in inactive projects",
                reason: "Untouched for over \(Describe.period(context.inactiveAfter)). Run your package manager's install to get them back.",
                confidence: .safe,
                items: nodeModules.sorted { $0.size > $1.size }
            ),
            Finding(
                id: "devCaches.buildOutput",
                category: category,
                title: "Build output in inactive projects",
                reason: "Untouched for over \(Describe.period(context.inactiveAfter)). Rebuilt on the next build.",
                confidence: .safe,
                items: buildOutput.sorted { $0.size > $1.size }
            ),
            Finding(
                id: "devCaches.pythonEnvironments",
                category: category,
                title: "Python environments in inactive projects",
                reason: "Untouched for over \(Describe.period(context.inactiveAfter)). Check that the dependencies are pinned first.",
                confidence: .review,
                items: environments.sorted { $0.size > $1.size }
            ),
        ].filter { !$0.items.isEmpty }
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
