import Foundation

public struct MinerSettings: Codable, Equatable {
    public var cpuPercent: Int
    public var batteryFloor: Int
    public var onlyWhenAway: Bool
    public var startAutomatically: Bool
    public var armed: Bool
    public var address: String
    public var pool: String

    public init(
        cpuPercent: Int = ANTSDefaults.cpuPercent,
        batteryFloor: Int = ANTSDefaults.batteryFloor,
        onlyWhenAway: Bool = true,
        startAutomatically: Bool = false,
        armed: Bool = false,
        address: String = "",
        pool: String = ANTSDefaults.pool
    ) {
        self.cpuPercent = cpuPercent
        self.batteryFloor = batteryFloor
        self.onlyWhenAway = onlyWhenAway
        self.startAutomatically = startAutomatically
        self.armed = armed
        self.address = address
        self.pool = pool
    }

    public static let `default` = MinerSettings()

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        cpuPercent = try container.decodeIfPresent(Int.self, forKey: .cpuPercent) ?? ANTSDefaults.cpuPercent
        batteryFloor = try container.decodeIfPresent(Int.self, forKey: .batteryFloor) ?? ANTSDefaults.batteryFloor
        onlyWhenAway = try container.decodeIfPresent(Bool.self, forKey: .onlyWhenAway) ?? true
        startAutomatically = try container.decodeIfPresent(Bool.self, forKey: .startAutomatically) ?? false
        armed = try container.decodeIfPresent(Bool.self, forKey: .armed) ?? false
        address = try container.decodeIfPresent(String.self, forKey: .address) ?? ""
        pool = try container.decodeIfPresent(String.self, forKey: .pool) ?? ANTSDefaults.pool
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(cpuPercent, forKey: .cpuPercent)
        try container.encode(batteryFloor, forKey: .batteryFloor)
        try container.encode(onlyWhenAway, forKey: .onlyWhenAway)
        try container.encode(startAutomatically, forKey: .startAutomatically)
        try container.encode(armed, forKey: .armed)
        try container.encode(address, forKey: .address)
        try container.encode(pool, forKey: .pool)
    }

    private enum CodingKeys: String, CodingKey {
        case cpuPercent, batteryFloor, onlyWhenAway, startAutomatically, armed, address, pool
    }

    public func sanitized() -> MinerSettings {
        var copy = self
        copy.cpuPercent = min(ANTSDefaults.cpuMax, max(ANTSDefaults.cpuMin, cpuPercent))
        copy.batteryFloor = min(ANTSDefaults.batteryMax, max(ANTSDefaults.batteryMin, batteryFloor))
        copy.address = normalizeAddress(address)
        let pool = pool.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.pool = pool.isEmpty ? ANTSDefaults.pool : pool
        return copy
    }
}

public enum SettingsFile {
    public static func load(from url: URL) -> MinerSettings {
        guard let data = try? Data(contentsOf: url) else { return .default }
        guard let settings = try? JSONDecoder().decode(MinerSettings.self, from: data) else { return .default }
        return settings.sanitized()
    }

    public static func save(_ settings: MinerSettings, to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(settings.sanitized())
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
