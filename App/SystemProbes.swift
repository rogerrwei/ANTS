import ANTSCore
import CoreGraphics
import Foundation
import IOKit
import IOKit.ps

enum SystemProbes {
    static func idleSeconds() -> Int {
        if let hid = hidIdleSeconds(), hid.isFinite, hid >= 0 {
            return Int(hid)
        }
        return cgIdleSeconds()
    }

    static func isHot() -> Bool {
        let state = ProcessInfo.processInfo.thermalState
        return state == .serious || state == .critical
    }

    static func power() -> PowerKind {
        guard let sources = powerSources() else { return .unknown }
        if sources.isEmpty { return .noBattery }

        var batteryPercent: Int?
        var drawingFromBattery = false
        for source in sources {
            guard source.type == kIOPSInternalBatteryType as String else { continue }
            batteryPercent = source.percent
            drawingFromBattery = source.state == kIOPSBatteryPowerValue as String
        }
        guard let batteryPercent else { return .noBattery }
        return drawingFromBattery ? .battery(percent: batteryPercent) : .pluggedIn
    }

    private struct Source {
        var type: String
        var state: String
        var percent: Int
    }

    private static func powerSources() -> [Source]? {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return nil }
        guard let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        var sources: [Source] = []
        for item in list {
            guard let raw = IOPSGetPowerSourceDescription(snapshot, item)?.takeUnretainedValue() as? [String: Any] else { continue }
            let current = integer(raw, kIOPSCurrentCapacityKey as String) ?? 0
            let capacity = integer(raw, kIOPSMaxCapacityKey as String) ?? 100
            let percent = capacity > 0 ? Int((Double(current) / Double(capacity) * 100).rounded()) : current
            sources.append(Source(
                type: raw[kIOPSTypeKey as String] as? String ?? "",
                state: raw[kIOPSPowerSourceStateKey as String] as? String ?? "",
                percent: min(100, max(0, percent))
            ))
        }
        return sources
    }

    private static func integer(_ raw: [String: Any], _ key: String) -> Int? {
        if let value = raw[key] as? Int { return value }
        if let value = raw[key] as? NSNumber { return value.intValue }
        return nil
    }

    private static func hidIdleSeconds() -> Double? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard let property = IORegistryEntryCreateCFProperty(service, "HIDIdleTime" as CFString, kCFAllocatorDefault, 0) else {
            return nil
        }
        let value = property.takeRetainedValue()
        guard let number = value as? NSNumber else { return nil }
        return number.doubleValue / 1_000_000_000
    }

    private static func cgIdleSeconds() -> Int {
        // kCGAnyInputEventType is ~0 and is not a named CGEventType case.
        let seconds = antsLastEventSeconds(1, UInt32.max)
        guard seconds.isFinite, seconds >= 0 else { return 0 }
        return Int(seconds)
    }
}

@_silgen_name("CGEventSourceSecondsSinceLastEventType")
private func antsLastEventSeconds(_ state: UInt32, _ eventType: UInt32) -> Double
