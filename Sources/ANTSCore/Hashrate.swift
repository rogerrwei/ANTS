import Foundation

public enum SpeedSample: Equatable {
    case rate(Double)
    case unavailable
}

public func parseSpeed(from line: String) -> SpeedSample? {
    let pattern = #"speed\s+10s/60s/15m\s+(\S+)\s+\S+\s+\S+\s+(MH/s|H/s)"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
    let range = NSRange(line.startIndex..<line.endIndex, in: line)
    guard let match = regex.firstMatch(in: line, range: range),
          match.numberOfRanges > 2,
          let tokenRange = Range(match.range(at: 1), in: line),
          let unitRange = Range(match.range(at: 2), in: line)
    else { return nil }
    let token = String(line[tokenRange])
    if token.lowercased() == "n/a" {
        return .unavailable
    }
    guard var value = Double(token), value.isFinite, value >= 0 else { return nil }
    if line[unitRange] == "MH/s" {
        value *= 1_000_000
    }
    return .rate(value)
}

public func parseHashrate(from line: String) -> Double? {
    if case .rate(let value) = parseSpeed(from: line) {
        return value
    }
    return nil
}

public func formatHashrate(_ hashesPerSecond: Double) -> String {
    guard hashesPerSecond.isFinite, hashesPerSecond >= 0 else { return "" }
    if hashesPerSecond >= 1000 {
        return String(format: "%.2f kH/s", hashesPerSecond / 1000)
    }
    if hashesPerSecond >= 10 {
        return String(format: "%.0f H/s", hashesPerSecond)
    }
    return String(format: "%.1f H/s", hashesPerSecond)
}

public func clipMinerLine(_ line: String, limit: Int = 140) -> String {
    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.count > limit else { return trimmed }
    return String(trimmed.prefix(limit - 1)) + "…"
}
