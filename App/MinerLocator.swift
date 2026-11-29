import Foundation

enum MinerLocator {
    static func find() -> URL? {
        let files = FileManager.default
        if let override = ProcessInfo.processInfo.environment["ANTS_XMRIG"], !override.isEmpty,
           files.isExecutableFile(atPath: override) {
            return URL(fileURLWithPath: override)
        }
        let home = files.homeDirectoryForCurrentUser.path
        let candidates = [
            "/opt/homebrew/bin/xmrig",
            "/usr/local/bin/xmrig",
            "/opt/local/bin/xmrig",
            home + "/homebrew/bin/xmrig"
        ]
        for path in candidates where files.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }
}
