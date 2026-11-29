public enum ANTSDefaults {
    public static let cpuPercent = 30
    public static let batteryFloor = 20
    public static let awaySeconds = 120
    public static let batteryHysteresis = 3
    public static let cpuMin = 5
    public static let cpuMax = 100
    public static let batteryMin = 10
    public static let batteryMax = 90
    /// SupportXMR's TLS port. The pool fee is separate from mining.
    public static let pool = "pool.supportxmr.com:443"
    /// XMRig's own default. One minute of every hundred goes to the XMRig developers.
    public static let donateLevel = 1
    public static let cpuStep = 5
}

public func formatClock(_ seconds: Int) -> String {
    let clamped = max(0, seconds)
    return String(format: "%d:%02d", clamped / 60, clamped % 60)
}

public func miningThreads(cpuPercent: Int, cores: Int) -> Int {
    let cores = max(1, cores)
    let percent = min(ANTSDefaults.cpuMax, max(1, cpuPercent))
    let raw = (Double(cores) * Double(percent) / 100).rounded()
    return min(cores, max(1, Int(raw)))
}

public func batteryResumePercent(floor: Int) -> Int {
    let floor = min(ANTSDefaults.batteryMax, max(ANTSDefaults.batteryMin, floor))
    return min(100, floor + ANTSDefaults.batteryHysteresis)
}
