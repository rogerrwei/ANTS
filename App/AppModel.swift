import ANTSCore
import Foundation
import ServiceManagement

final class AppModel: ObservableObject {
    @Published var settings: MinerSettings
    @Published var cpuDraft: Int
    @Published var addressDraft: String
    @Published var poolDraft: String
    @Published private(set) var statusLine = "Off."
    @Published private(set) var isMining = false
    @Published private(set) var minerMissing = true
    @Published private(set) var hasBattery = true
    @Published private(set) var loginNote: String?
    @Published private(set) var saveError: String?

    private let supportURL: URL
    private let settingsURL: URL
    private let miner = MinerProcess()
    private var decision = Policy.decide(settings: .default, snapshot: MachineSnapshot(
        idleSeconds: 0,
        power: .unknown,
        thermalHot: false,
        minerInstalled: false,
        batteryHoldLatched: false,
        cores: 1
    ))
    private var batteryHoldLatched = false
    private var nextSpawn = Date.distantPast
    private var failures = 0
    private var lastCrashLine: String?
    private var awake: NSObjectProtocol?
    private var resident: NSObjectProtocol?
    private var didShutdown = false

    init() {
        supportURL = SupportPaths.directory()
        settingsURL = supportURL.appendingPathComponent("settings.json")
        var loaded = SettingsFile.load(from: settingsURL)
        if loaded.startAutomatically {
            loaded.armed = true
        }
        loaded = loaded.sanitized()
        settings = loaded
        cpuDraft = loaded.cpuPercent
        addressDraft = loaded.address
        poolDraft = loaded.pool
        resident = ProcessInfo.processInfo.beginActivity(
            options: [.suddenTerminationDisabled, .automaticTerminationDisabled],
            reason: "ANTS stays in the menu bar"
        )
        miner.onChange = { [weak self] in
            self?.publish()
        }
        miner.onExit = { [weak self] intentional, _, errorLine in
            guard let self else { return }
            if intentional {
                self.failures = 0
                return
            }
            self.failures += 1
            let delay = min(30, 2 * self.failures)
            self.nextSpawn = Date().addingTimeInterval(TimeInterval(delay))
            self.lastCrashLine = errorLine
            self.publish()
        }
        applyLoginItem()
        tick()
    }

    func tick() {
        guard !didShutdown else { return }
        let snapshot = currentSnapshot()
        decision = Policy.decide(settings: settings, snapshot: snapshot)
        batteryHoldLatched = decision.batteryHoldLatched
        switch snapshot.power {
        case .noBattery:
            hasBattery = false
        case .pluggedIn, .battery, .unknown:
            hasBattery = true
        }
        syncMiner()
        if miner.isRunning, !miner.isPaused, miner.hashrate != nil {
            failures = 0
            lastCrashLine = nil
            nextSpawn = .distantPast
        }
        publish()
    }

    func pressButton() {
        let wasArmed = settings.armed
        commitDrafts()
        if wasArmed {
            settings.armed = false
        } else {
            var preview = settings
            preview.armed = true
            let next = Policy.decide(settings: preview, snapshot: currentSnapshot())
            guard next.canArm else {
                save()
                tick()
                return
            }
            settings.armed = true
            failures = 0
            nextSpawn = .distantPast
            lastCrashLine = nil
        }
        save()
        tick()
    }

    func setAway(_ on: Bool) {
        settings.onlyWhenAway = on
        save()
        tick()
    }

    func setStartAutomatically(_ on: Bool) {
        settings.startAutomatically = on
        if on {
            settings.armed = true
            failures = 0
            nextSpawn = .distantPast
            lastCrashLine = nil
        }
        save()
        applyLoginItem()
        tick()
    }

    func setBatteryFloor(_ percent: Int) {
        settings.batteryFloor = min(ANTSDefaults.batteryMax, max(ANTSDefaults.batteryMin, percent))
    }

    func commitCPU() {
        let next = min(ANTSDefaults.cpuMax, max(ANTSDefaults.cpuMin, cpuDraft))
        cpuDraft = next
        guard next != settings.cpuPercent else { return }
        settings.cpuPercent = next
        save()
        tick()
    }

    func commitBattery() {
        save()
    }

    func commitDrafts() {
        settings.address = addressDraft
        settings.pool = poolDraft
        settings = settings.sanitized()
        addressDraft = settings.address
        poolDraft = settings.pool
        save()
    }

    func shutdown() {
        guard !didShutdown else { return }
        didShutdown = true
        commitDrafts()
        miner.stopAndWait()
        if let awake {
            ProcessInfo.processInfo.endActivity(awake)
            self.awake = nil
        }
        if let resident {
            ProcessInfo.processInfo.endActivity(resident)
            self.resident = nil
        }
    }

    private func currentSnapshot() -> MachineSnapshot {
        MachineSnapshot(
            idleSeconds: SystemProbes.idleSeconds(),
            power: SystemProbes.power(),
            thermalHot: SystemProbes.isHot(),
            minerInstalled: MinerLocator.find() != nil,
            batteryHoldLatched: batteryHoldLatched,
            cores: max(1, ProcessInfo.processInfo.processorCount)
        )
    }

    private func syncMiner() {
        guard decision.keepProcess, let xmrig = MinerLocator.find() else {
            miner.stop()
            setAwake(false)
            return
        }
        if miner.isRunning && !miner.matches(settings: settings, cores: decision.cores) {
            miner.stop()
            setAwake(false)
            return
        }
        if !miner.isRunning {
            guard decision.mine, secondsUntilSpawn() == nil else {
                setAwake(false)
                return
            }
            if let error = miner.spawn(xmrig: xmrig, settings: settings, cores: decision.cores, directory: supportURL) {
                failures += 1
                let delay = min(30, 2 * failures)
                nextSpawn = Date().addingTimeInterval(TimeInterval(delay))
                lastCrashLine = error
            }
            setAwake(miner.isRunning && !miner.isPaused)
            return
        }
        if decision.mine {
            miner.resume()
        } else {
            miner.pause()
        }
        setAwake(miner.isRunning && !miner.isPaused)
    }

    private func publish() {
        minerMissing = MinerLocator.find() == nil
        isMining = miner.isRunning && !miner.isPaused && decision.mine
        let rate = (miner.isRunning && !miner.isPaused) ? miner.hashrate : nil
        if decision.mine, !miner.isRunning, let wait = secondsUntilSpawn() {
            var line = "The miner stopped. Trying again in \(wait)s."
            if let lastCrashLine, !lastCrashLine.isEmpty {
                line += " " + lastCrashLine
            }
            statusLine = line
        } else {
            statusLine = StatusCopy.line(
                decision: decision,
                floor: settings.batteryFloor,
                hashrate: rate,
                onlyWhenAway: settings.onlyWhenAway
            )
        }
    }

    private func secondsUntilSpawn() -> Int? {
        let remaining = nextSpawn.timeIntervalSinceNow
        guard remaining > 0 else { return nil }
        return max(1, Int(ceil(remaining)))
    }

    private func setAwake(_ mining: Bool) {
        if mining {
            if awake == nil {
                awake = ProcessInfo.processInfo.beginActivity(
                    options: [.idleSystemSleepDisabled],
                    reason: "ANTS is mining"
                )
            }
        } else if let awake {
            ProcessInfo.processInfo.endActivity(awake)
            self.awake = nil
        }
    }

    private func save() {
        do {
            try SettingsFile.save(settings, to: settingsURL)
            saveError = nil
        } catch {
            saveError = error.localizedDescription
        }
    }

    private func applyLoginItem() {
        let service = SMAppService.mainApp
        do {
            if settings.startAutomatically {
                if service.status == .notRegistered {
                    try service.register()
                }
            } else if service.status == .enabled || service.status == .requiresApproval {
                try service.unregister()
            }
            if settings.startAutomatically, service.status == .requiresApproval {
                loginNote = "Allow ANTS in System Settings, General, Login Items."
            } else {
                loginNote = nil
            }
        } catch {
            loginNote = error.localizedDescription
        }
    }
}
