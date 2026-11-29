import Foundation

public func parseHashrate(from line: String) -> Double? {
    let pattern = #"speed\s+10s/60s/15m\s+([0-9]+(?:\.[0-9]+)?)"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
    let range = NSRange(line.startIndex..<line.endIndex, in: line)
    guard let match = regex.firstMatch(in: line, range: range),
          match.numberOfRanges > 1,
          let capture = Range(match.range(at: 1), in: line)
    else { return nil }
    return Double(line[capture])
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
