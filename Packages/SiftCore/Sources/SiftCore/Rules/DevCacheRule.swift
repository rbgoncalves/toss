import Foundation

/// Tool caches with known locations, plus dependency folders in projects nobody touched lately.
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

    enum DependencyKind: Sendable {
        case nodeModules
        case pythonEnvironment
    }

    /// Files whose change means someone worked on the project.
    static let activityMarkers = [
        "package.json", "package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lockb",
        "requirements.txt", "pyproject.toml", "poetry.lock", "uv.lock", "Pipfile.lock",
        ".git/index", ".git/HEAD",
    ]

    /// Folders that are never project roots or are too costly to walk.
    static let skippedFolders: Set<String> = ["Library", "Pods", "DerivedData", "build", "dist", "target", "vendor"]

    func inactiveDependencyFindings(in context: ScanContext) -> [Finding] {
        var nodeModules: [FileItem] = []
        var environments: [FileItem] = []

        for (folder, kind) in Self.dependencyFolders(in: context.projectRoots) {
            let project = folder.deletingLastPathComponent()
            guard let lastActive = Self.lastActivity(of: project),
                  context.now.timeIntervalSince(lastActive) > context.inactiveAfter
            else { continue }

            let item = FileItem(
                url: folder,
                size: FS.allocatedSize(of: folder),
                detail: "\(project.lastPathComponent) · last active \(Describe.relative(lastActive, to: context.now))"
            )
            switch kind {
            case .nodeModules: nodeModules.append(item)
            case .pythonEnvironment: environments.append(item)
            }
        }

        return [
            Finding(
                id: "devCaches.nodeModules",
                category: category,
                title: "node_modules in inactive projects",
                reason: "Untouched for 3+ months. Run your package manager's install to get them back.",
                confidence: .safe,
                items: nodeModules.sorted { $0.size > $1.size }
            ),
            Finding(
                id: "devCaches.pythonEnvironments",
                category: category,
                title: "Python environments in inactive projects",
                reason: "Untouched for 3+ months. Check that the dependencies are pinned first.",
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
