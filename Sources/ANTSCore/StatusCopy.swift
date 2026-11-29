public enum StatusCopy {
    public static func line(decision: Decision, floor: Int, hashrate: String?, onlyWhenAway: Bool) -> String {
        switch decision.reason {
        case .off:
            return "Off."
        case .needMiner:
            return "XMRig isn't on this Mac. Install it with brew install xmrig."
        case .needAddress:
            return "Paste a Monero address. ANTS never asks for a seed phrase."
        case .badPool:
            return "Pool should look like pool.example.com:443."
        case .powerUnknown:
            return "Checking power."
        case .hot:
            return "Paused. This Mac is too hot."
        case .battery(let percent):
            let resume = batteryResumePercent(floor: floor)
            if onlyWhenAway {
                return "Paused. Battery is \(percent)%. The hold clears on power, or at \(resume)%."
            }
            return "Paused. Battery is \(percent)%. It starts again on power, or at \(resume)%."
        case .away(let idle):
            if idle < 5 {
                return "You're back. Mining starts after 2 quiet minutes."
            }
            return "Still for \(formatClock(idle)) of 2:00."
        case .mining:
            let cores = "\(decision.threads) of \(decision.cores) cores"
            let whereText = decision.onBattery ? "Mining on battery" : "Mining"
            if let hashrate, !hashrate.isEmpty {
                return "\(whereText) · \(cores) · \(hashrate)"
            }
            return "Starting · \(cores)."
        }
    }
}
