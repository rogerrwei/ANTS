public enum PowerKind: Equatable {
    case pluggedIn
    case battery(percent: Int)
    case noBattery
    case unknown
}

public enum Reason: Equatable {
    case off
    case needMiner
    case needAddress
    case badPool
    case powerUnknown
    case hot
    case battery(percent: Int)
    case away(idle: Int)
    case mining
}

public struct MachineSnapshot: Equatable {
    public var idleSeconds: Int
    public var power: PowerKind
    public var thermalHot: Bool
    public var minerInstalled: Bool
    public var batteryHoldLatched: Bool
    public var cores: Int

    public init(
        idleSeconds: Int,
        power: PowerKind,
        thermalHot: Bool,
        minerInstalled: Bool,
        batteryHoldLatched: Bool,
        cores: Int
    ) {
        self.idleSeconds = idleSeconds
        self.power = power
        self.thermalHot = thermalHot
        self.minerInstalled = minerInstalled
        self.batteryHoldLatched = batteryHoldLatched
        self.cores = cores
    }
}

public struct Decision: Equatable {
    public var mine: Bool
    public var reason: Reason
    public var batteryHoldLatched: Bool
    public var onBattery: Bool
    public var threads: Int
    public var cores: Int

    public var canArm: Bool {
        switch reason {
        case .needMiner, .needAddress, .badPool:
            return false
        case .off, .powerUnknown, .hot, .battery, .away, .mining:
            return true
        }
    }

    /// Keep the miner process only while ANTS is armed and the inputs are usable.
    /// Away, heat, and the battery floor pause it. They do not quit it.
    public var keepProcess: Bool {
        switch reason {
        case .off, .needMiner, .needAddress, .badPool:
            return false
        case .powerUnknown, .hot, .battery, .away, .mining:
            return true
        }
    }
}

public enum Policy {
    public static func decide(settings: MinerSettings, snapshot: MachineSnapshot) -> Decision {
        let settings = settings.sanitized()
        let cores = max(1, snapshot.cores)
        let threads = miningThreads(cpuPercent: settings.cpuPercent, cores: cores)
        let idle = max(0, snapshot.idleSeconds)
        let gate = batteryGate(
            power: snapshot.power,
            floor: settings.batteryFloor,
            latched: snapshot.batteryHoldLatched
        )

        let addressOK = isValidMoneroAddress(settings.address)
        let poolOK = parsePool(settings.pool) != nil

        var mine = true
        var reason = Reason.mining
        if !snapshot.minerInstalled {
            mine = false
            reason = .needMiner
        } else if !addressOK {
            mine = false
            reason = .needAddress
        } else if !poolOK {
            mine = false
            reason = .badPool
        } else if !settings.armed {
            mine = false
            reason = .off
        } else if snapshot.power == .unknown {
            mine = false
            reason = .powerUnknown
        } else if snapshot.thermalHot {
            mine = false
            reason = .hot
        } else if gate.block {
            mine = false
            reason = .battery(percent: gate.percent)
        } else if settings.onlyWhenAway && idle < ANTSDefaults.awaySeconds {
            mine = false
            reason = .away(idle: idle)
        }

        return Decision(
            mine: mine,
            reason: reason,
            batteryHoldLatched: gate.latched,
            onBattery: gate.onBattery,
            threads: threads,
            cores: cores
        )
    }
}

private struct BatteryGate {
    var block: Bool
    var latched: Bool
    var percent: Int
    var onBattery: Bool
}

private func batteryGate(power: PowerKind, floor: Int, latched: Bool) -> BatteryGate {
    switch power {
    case .pluggedIn, .noBattery:
        return BatteryGate(block: false, latched: false, percent: 0, onBattery: false)
    case .unknown:
        return BatteryGate(block: false, latched: latched, percent: 0, onBattery: false)
    case .battery(let percent):
        let percent = min(100, max(0, percent))
        if percent <= floor {
            return BatteryGate(block: true, latched: true, percent: percent, onBattery: true)
        }
        if latched && percent < batteryResumePercent(floor: floor) {
            return BatteryGate(block: true, latched: true, percent: percent, onBattery: true)
        }
        return BatteryGate(block: false, latched: false, percent: percent, onBattery: true)
    }
}
