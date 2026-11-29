import Foundation

public struct PoolEndpoint: Equatable {
    public var host: String
    public var port: Int
    public var tls: Bool

    public var url: String { "\(host):\(port)" }

    public init(host: String, port: Int, tls: Bool) {
        self.host = host
        self.port = port
        self.tls = tls
    }
}

public func parsePool(_ raw: String) -> PoolEndpoint? {
    var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return nil }

    var tlsFromPrefix = false
    var plainTCP = false
    let lower = text.lowercased()
    let sslPrefixes = ["stratum+ssl://", "stratum+tls://", "ssl://", "tls://"]
    for prefix in sslPrefixes where lower.hasPrefix(prefix) {
        tlsFromPrefix = true
        text = String(text.dropFirst(prefix.count))
        break
    }
    if text.lowercased().hasPrefix("stratum+tcp://") {
        plainTCP = true
        text = String(text.dropFirst("stratum+tcp://".count))
    }

    guard let colon = text.lastIndex(of: ":"), colon != text.startIndex else { return nil }
    let host = String(text[..<colon])
    let portText = String(text[text.index(after: colon)...])
    guard let port = Int(portText), (1...65535).contains(port) else { return nil }
    guard let match = host.range(of: #"\A[A-Za-z0-9.-]{1,253}\z"#, options: .regularExpression),
          match == host.startIndex..<host.endIndex
    else { return nil }
    guard !host.hasPrefix("."), !host.hasSuffix("."), !host.contains("..") else { return nil }

    let tls = !plainTCP && (tlsFromPrefix || port == 443 || port == 9000)
    return PoolEndpoint(host: host, port: port, tls: tls)
}
