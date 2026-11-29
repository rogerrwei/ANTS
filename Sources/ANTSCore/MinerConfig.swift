import Foundation

public struct MinerLaunch: Equatable {
    public var config: Data
    public var threads: Int
    public var poolURL: String
    public var tls: Bool
}

public func makeMinerLaunch(settings: MinerSettings, cores: Int) -> MinerLaunch? {
    let settings = settings.sanitized()
    guard isValidMoneroAddress(settings.address), let pool = parsePool(settings.pool) else { return nil }
    let threads = miningThreads(cpuPercent: settings.cpuPercent, cores: cores)
    let config = XMRigFile(
        autosave: false,
        background: false,
        colors: false,
        donateLevel: ANTSDefaults.donateLevel,
        cpu: .init(
            enabled: true,
            maxThreadsHint: settings.cpuPercent,
            priority: 2,
            yield: true,
            rx: Array(repeating: -1, count: threads)
        ),
        randomx: .init(mode: "auto"),
        pools: [
            .init(
                url: pool.url,
                user: settings.address,
                pass: "x",
                rigId: "ants",
                keepalive: true,
                tls: pool.tls,
                coin: "monero"
            )
        ],
        pauseOnBattery: false,
        pauseOnActive: false
    )
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    guard let data = try? encoder.encode(config) else { return nil }
    return MinerLaunch(config: data, threads: threads, poolURL: pool.url, tls: pool.tls)
}

private struct XMRigFile: Encodable {
    var autosave: Bool
    var background: Bool
    var colors: Bool
    var donateLevel: Int
    var cpu: CPU
    var randomx: RandomX
    var pools: [Pool]
    var pauseOnBattery: Bool
    var pauseOnActive: Bool

    struct CPU: Encodable {
        var enabled: Bool
        var maxThreadsHint: Int
        var priority: Int
        var yield: Bool
        var rx: [Int]

        enum CodingKeys: String, CodingKey {
            case enabled
            case maxThreadsHint = "max-threads-hint"
            case priority
            case yield
            case rx
        }
    }

    struct RandomX: Encodable {
        var mode: String
    }

    struct Pool: Encodable {
        var url: String
        var user: String
        var pass: String
        var rigId: String
        var keepalive: Bool
        var tls: Bool
        var coin: String

        enum CodingKeys: String, CodingKey {
            case url, user, pass, keepalive, tls, coin
            case rigId = "rig-id"
        }
    }

    enum CodingKeys: String, CodingKey {
        case autosave, background, colors, cpu, randomx, pools
        case donateLevel = "donate-level"
        case pauseOnBattery = "pause-on-battery"
        case pauseOnActive = "pause-on-active"
    }
}
