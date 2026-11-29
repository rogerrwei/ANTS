private let moneroAlphabet = Set("123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz")

public func normalizeAddress(_ raw: String) -> String {
    var text = raw.filter { !$0.isWhitespace }
    if text.lowercased().hasPrefix("monero:") {
        text = String(text.dropFirst("monero:".count))
        if let query = text.firstIndex(of: "?") {
            text = String(text[..<query])
        }
    }
    return text
}

public func isValidMoneroAddress(_ raw: String) -> Bool {
    let text = normalizeAddress(raw)
    guard text.count == 95 || text.count == 106 else { return false }
    guard text.first == "4" || text.first == "8" else { return false }
    return text.allSatisfy { moneroAlphabet.contains($0) }
}
