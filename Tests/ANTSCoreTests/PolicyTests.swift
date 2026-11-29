import XCTest
@testable import ANTSCore

final class PolicyTests: XCTestCase {
    private func address(prefix: Character = "4", length: Int = 95) -> String {
        String(prefix) + String(repeating: "A", count: length - 1)
    }

    private func armed(away: Bool = true, floor: Int = 20, cpu: Int = 30) -> MinerSettings {
        MinerSettings(
            cpuPercent: cpu,
            batteryFloor: floor,
            onlyWhenAway: away,
            startAutomatically: false,
            armed: true,
            address: address(),
            pool: ANTSDefaults.pool
        )
    }

    private func snapshot(
        idle: Int = 500,
        power: PowerKind = .pluggedIn,
        hot: Bool = false,
        miner: Bool = true,
        latched: Bool = false,
        cores: Int = 8
    ) -> MachineSnapshot {
        MachineSnapshot(
            idleSeconds: idle,
            power: power,
            thermalHot: hot,
            minerInstalled: miner,
            batteryHoldLatched: latched,
            cores: cores
        )
    }

    func testAwayWaitsTwoMinutesThenMines() {
        let early = Policy.decide(settings: armed(), snapshot: snapshot(idle: 119))
        XCTAssertFalse(early.mine)
        XCTAssertEqual(early.reason, .away(idle: 119))
        XCTAssertTrue(early.keepProcess)

        let ready = Policy.decide(settings: armed(), snapshot: snapshot(idle: 120))
        XCTAssertTrue(ready.mine)
        XCTAssertEqual(ready.reason, .mining)
    }

    func testComingBackPausesImmediately() {
        let back = Policy.decide(settings: armed(), snapshot: snapshot(idle: 0))
        XCTAssertFalse(back.mine)
        XCTAssertEqual(back.reason, .away(idle: 0))
        XCTAssertEqual(
            StatusCopy.line(decision: back, floor: 20, hashrate: nil, onlyWhenAway: true),
            "You're back. Mining starts after 2 quiet minutes."
        )
    }

    func testImmediateModeMinesWhileActive() {
        let decision = Policy.decide(settings: armed(away: false), snapshot: snapshot(idle: 0))
        XCTAssertTrue(decision.mine)
        XCTAssertEqual(decision.reason, .mining)
    }

    func testStoppedStaysOffEvenWhenIdle() {
        var settings = armed()
        settings.armed = false
        let decision = Policy.decide(settings: settings, snapshot: snapshot(idle: 999, power: .pluggedIn))
        XCTAssertFalse(decision.mine)
        XCTAssertEqual(decision.reason, .off)
        XCTAssertFalse(decision.keepProcess)
        XCTAssertTrue(decision.canArm)
    }

    func testMinesOnBatteryAboveTheFloorAndOnPower() {
        let onBattery = Policy.decide(
            settings: armed(away: false, floor: 20),
            snapshot: snapshot(idle: 0, power: .battery(percent: 21))
        )
        XCTAssertTrue(onBattery.mine)
        XCTAssertTrue(onBattery.onBattery)

        let plugged = Policy.decide(
            settings: armed(away: false, floor: 40),
            snapshot: snapshot(idle: 0, power: .pluggedIn)
        )
        XCTAssertTrue(plugged.mine)
        XCTAssertFalse(plugged.onBattery)
        XCTAssertFalse(plugged.batteryHoldLatched)
    }

    func testBatteryFloorStopsAndHysteresisHolds() {
        let stopped = Policy.decide(
            settings: armed(away: false),
            snapshot: snapshot(power: .battery(percent: 20))
        )
        XCTAssertFalse(stopped.mine)
        XCTAssertEqual(stopped.reason, .battery(percent: 20))
        XCTAssertTrue(stopped.batteryHoldLatched)
        XCTAssertEqual(
            StatusCopy.line(decision: stopped, floor: 20, hashrate: nil, onlyWhenAway: false),
            "Paused. Battery is 20%. It starts again on power, or at 23%."
        )

        let stillHeld = Policy.decide(
            settings: armed(away: false),
            snapshot: snapshot(power: .battery(percent: 22), latched: true)
        )
        XCTAssertFalse(stillHeld.mine)
        XCTAssertTrue(stillHeld.batteryHoldLatched)

        let released = Policy.decide(
            settings: armed(away: false),
            snapshot: snapshot(power: .battery(percent: 23), latched: true)
        )
        XCTAssertTrue(released.mine)
        XCTAssertFalse(released.batteryHoldLatched)
    }

    func testUnknownPowerKeepsTheBatteryHold() {
        let unknown = Policy.decide(
            settings: armed(away: false),
            snapshot: snapshot(power: .unknown, latched: true)
        )
        XCTAssertFalse(unknown.mine)
        XCTAssertEqual(unknown.reason, .powerUnknown)
        XCTAssertTrue(unknown.batteryHoldLatched)

        let stillHeld = Policy.decide(
            settings: armed(away: false),
            snapshot: snapshot(power: .battery(percent: 21), latched: unknown.batteryHoldLatched)
        )
        XCTAssertFalse(stillHeld.mine)
        XCTAssertEqual(stillHeld.reason, .battery(percent: 21))
        XCTAssertTrue(stillHeld.batteryHoldLatched)
    }

    func testAwayModeDoesNotPromiseMiningWhenTheBatteryHoldClears() {
        let stopped = Policy.decide(
            settings: armed(away: true),
            snapshot: snapshot(idle: 0, power: .battery(percent: 15))
        )
        XCTAssertEqual(stopped.reason, .battery(percent: 15))
        let line = StatusCopy.line(decision: stopped, floor: 20, hashrate: nil, onlyWhenAway: true)
        XCTAssertEqual(line, "Paused. Battery is 15%. The hold clears on power, or at 23%.")
        XCTAssertFalse(line.contains("starts again"))
        XCTAssertEqual(batteryResumePercent(floor: 5), 13)
    }

    func testPluggingInClearsTheBatteryHold() {
        let decision = Policy.decide(
            settings: armed(away: false),
            snapshot: snapshot(power: .pluggedIn, latched: true)
        )
        XCTAssertTrue(decision.mine)
        XCTAssertFalse(decision.batteryHoldLatched)
    }

    func testDesktopHasNoBatteryFloor() {
        let decision = Policy.decide(
            settings: armed(away: false, floor: 80),
            snapshot: snapshot(power: .noBattery)
        )
        XCTAssertTrue(decision.mine)
    }

    func testHeatAndMissingPiecesBlockMining() {
        let hot = Policy.decide(settings: armed(away: false), snapshot: snapshot(hot: true))
        XCTAssertEqual(hot.reason, .hot)
        XCTAssertFalse(hot.mine)
        XCTAssertTrue(hot.keepProcess)

        let missing = Policy.decide(settings: armed(away: false), snapshot: snapshot(miner: false))
        XCTAssertEqual(missing.reason, .needMiner)
        XCTAssertFalse(missing.canArm)

        var noAddress = armed(away: false)
        noAddress.address = ""
        XCTAssertEqual(
            Policy.decide(settings: noAddress, snapshot: snapshot()).reason,
            .needAddress
        )

        var badPool = armed(away: false)
        badPool.pool = "not a pool"
        XCTAssertEqual(
            Policy.decide(settings: badPool, snapshot: snapshot()).reason,
            .badPool
        )

        let unknown = Policy.decide(settings: armed(away: false), snapshot: snapshot(power: .unknown))
        XCTAssertEqual(unknown.reason, .powerUnknown)
        XCTAssertFalse(unknown.mine)
        XCTAssertTrue(unknown.canArm)
    }

    func testBlockersOutrankTheBattery() {
        var settings = armed(away: false)
        settings.address = "nope"
        let decision = Policy.decide(
            settings: settings,
            snapshot: snapshot(power: .battery(percent: 5))
        )
        XCTAssertEqual(decision.reason, .needAddress)
        XCTAssertTrue(decision.batteryHoldLatched)
    }

    func testThreadCountFollowsThePercentage() {
        XCTAssertEqual(miningThreads(cpuPercent: 30, cores: 8), 2)
        XCTAssertEqual(miningThreads(cpuPercent: 5, cores: 8), 1)
        XCTAssertEqual(miningThreads(cpuPercent: 100, cores: 8), 8)
        XCTAssertEqual(miningThreads(cpuPercent: 33, cores: 10), 3)
        XCTAssertEqual(miningThreads(cpuPercent: 50, cores: 1), 1)

        let decision = Policy.decide(settings: armed(away: false, cpu: 30), snapshot: snapshot(cores: 8))
        XCTAssertEqual(decision.threads, 2)
        XCTAssertEqual(decision.cores, 8)
        XCTAssertEqual(
            StatusCopy.line(decision: decision, floor: 20, hashrate: "1.20 kH/s", onlyWhenAway: false),
            "Mining · 2 of 8 cores · 1.20 kH/s"
        )
    }

    func testMiningOnBatteryIsLabeled() {
        let decision = Policy.decide(
            settings: armed(away: false),
            snapshot: snapshot(power: .battery(percent: 80))
        )
        XCTAssertEqual(
            StatusCopy.line(decision: decision, floor: 20, hashrate: nil, onlyWhenAway: false),
            "Starting · 2 of 8 cores."
        )
        XCTAssertEqual(
            StatusCopy.line(decision: decision, floor: 20, hashrate: "400 H/s", onlyWhenAway: false),
            "Mining on battery · 2 of 8 cores · 400 H/s"
        )
    }

    func testSettingsClampAndRoundTrip() throws {
        var messy = MinerSettings(
            cpuPercent: 400,
            batteryFloor: 1,
            onlyWhenAway: false,
            startAutomatically: true,
            armed: true,
            address: " monero:\(address())?tx_amount=1 ",
            pool: "  "
        )
        let clean = messy.sanitized()
        XCTAssertEqual(clean.cpuPercent, 100)
        XCTAssertEqual(clean.batteryFloor, 10)
        XCTAssertEqual(clean.pool, ANTSDefaults.pool)
        XCTAssertEqual(clean.address, address())
        XCTAssertTrue(isValidMoneroAddress(clean.address))

        messy.cpuPercent = 0
        XCTAssertEqual(messy.sanitized().cpuPercent, 5)

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let url = directory.appendingPathComponent("settings.json")
        try SettingsFile.save(clean, to: url)
        XCTAssertEqual(SettingsFile.load(from: url), clean)
        try Data("not json".utf8).write(to: url)
        XCTAssertEqual(SettingsFile.load(from: url), .default)
        try? FileManager.default.removeItem(at: directory)
    }

    func testAddressRules() {
        XCTAssertTrue(isValidMoneroAddress(address()))
        XCTAssertTrue(isValidMoneroAddress(address(prefix: "8")))
        XCTAssertTrue(isValidMoneroAddress(address(length: 106)))
        XCTAssertFalse(isValidMoneroAddress(address(prefix: "1")))
        XCTAssertFalse(isValidMoneroAddress(String(repeating: "4", count: 94)))
        XCTAssertFalse(isValidMoneroAddress(address() + "0"))
        XCTAssertFalse(isValidMoneroAddress("4" + String(repeating: "0", count: 94)))
    }
}
