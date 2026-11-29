import Foundation

enum SupportPaths {
    static func directory() -> URL {
        let fallback = FileManager.default.temporaryDirectory.appendingPathComponent("ANTS", isDirectory: true)
        let base: URL
        if let found = try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) {
            base = found.appendingPathComponent("ANTS", isDirectory: true)
        } else {
            base = fallback
        }
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }
}
