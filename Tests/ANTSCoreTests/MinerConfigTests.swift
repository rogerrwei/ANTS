import XCTest
@testable import ANTSCore

final class MinerConfigTests: XCTestCase {
    private func settings() -> MinerSettings {
        MinerSettings(
            cpuPercent: 30,
            batteryFloor: 20,
            onlyWhenAway: true,
            armed: true,
            address: "4" + String(repeating: "B", count: 94),
            pool: "tls://pool.supportxmr.com:3333"
        )
    }

    func testLaunchConfigUsesTheChosenShareAndLeavesPausesToANTS() throws {
        let launch = try XCTUnwrap(makeMinerLaunch(settings: settings(), cores: 8))
        XCTAssertEqual(launch.threads, 2)
        XCTAssertTrue(launch.tls)
        XCTAssertEqual(launch.poolURL, "pool.supportxmr.com:3333")

        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: launch.config) as? [String: Any])
        XCTAssertEqual(json["autosave"] as? Bool, false)
        XCTAssertEqual(json["background"] as? Bool, false)
        XCTAssertEqual(json["donate-level"] as? Int, 1)
        XCTAssertEqual(json["pause-on-battery"] as? Bool, false)
        XCTAssertEqual(json["pause-on-active"] as? Bool, false)

        let cpu = try XCTUnwrap(json["cpu"] as? [String: Any])
        XCTAssertEqual(cpu["max-threads-hint"] as? Int, 30)
        XCTAssertEqual(cpu["priority"] as? Int, 2)
        XCTAssertEqual(cpu["yield"] as? Bool, true)
        XCTAssertEqual(cpu["rx"] as? [Int], [-1, -1])

        let pools = try XCTUnwrap(json["pools"] as? [[String: Any]])
        XCTAssertEqual(pools.count, 1)
        XCTAssertEqual(pools[0]["user"] as? String, settings().address)
        XCTAssertEqual(pools[0]["tls"] as? Bool, true)
        XCTAssertEqual(pools[0]["coin"] as? String, "monero")
        XCTAssertEqual(pools[0]["rig-id"] as? String, "ants")
        XCTAssertEqual(pools[0]["url"] as? String, "pool.supportxmr.com:3333")

        let text = String(decoding: launch.config, as: UTF8.self)
        XCTAssertFalse(text.contains("0.0.0.0"))
        XCTAssertNil(makeMinerLaunch(settings: MinerSettings(address: "nope"), cores: 4))
    }

    func testPoolParserRejectsShellAndGuessesTLS() {
        XCTAssertEqual(parsePool("pool.supportxmr.com:443")?.tls, true)
        XCTAssertEqual(parsePool("pool.supportxmr.com:3333")?.tls, false)
        XCTAssertEqual(parsePool("stratum+tcp://pool.supportxmr.com:5555")?.url, "pool.supportxmr.com:5555")
        XCTAssertEqual(parsePool("stratum+tcp://pool.supportxmr.com:443")?.tls, false)
        XCTAssertEqual(parsePool("pool.supportxmr.com:9000")?.tls, true)
        XCTAssertNil(parsePool("pool.example.com\n:3333"))
        XCTAssertNil(parsePool("pool.supportxmr.com:443; rm -rf /"))
        XCTAssertNil(parsePool("host"))
        XCTAssertNil(parsePool("bad host:3333"))
        XCTAssertNil(parsePool("host:99999"))
    }

    func testHashrateParsing() {
        let line = "[2026-01-01 00:00:00.000]  miner    speed 10s/60s/15m 1500.5 1480.0 n/a H/s max 1600.0 H/s"
        XCTAssertEqual(parseHashrate(from: line), 1500.5)
        XCTAssertEqual(
            parseSpeed(from: "speed 10s/60s/15m n/a n/a n/a H/s max n/a H/s"),
            .unavailable
        )
        XCTAssertEqual(
            parseSpeed(from: "speed 10s/60s/15m 1.50 1.48 1.47 MH/s max 1.60 MH/s"),
            .rate(1_500_000)
        )
        XCTAssertNil(parseHashrate(from: "speed 10s/60s/15m n/a 10.0 n/a H/s"))
        XCTAssertEqual(formatHashrate(1500.5), "1.50 kH/s")
        XCTAssertEqual(formatHashrate(400), "400 H/s")
        XCTAssertEqual(formatHashrate(1.2), "1.2 H/s")
        XCTAssertNil(parseHashrate(from: "connect error: Connection refused"))
        XCTAssertEqual(
            clipMinerLine(String(repeating: "e", count: 200)).count,
            140
        )
    }
}
