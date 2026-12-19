import Foundation

/// Looks at one part of the disk and suggests findings for one category.
public protocol Rule: Sendable {
    var category: CleanupCategory { get }
    func run(in context: ScanContext) async throws -> [Finding]
}
