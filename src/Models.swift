import Foundation

struct ProxyNode: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var address: String
    var port: Int
    var uuid: String
    var sni: String
    var wsPath: String
    var wsHost: String
    var fingerprint: String = "chrome"
    var encryption: String = "none"
    var flow: String = ""
    var pinned: Bool = false

    var badge: String {
        let token = name.split(separator: "_").first.map(String.init) ?? name
        return String(token.prefix(2)).uppercased()
    }

    var endpoint: String { "\(address):\(port)" }
}


func parseVLESS(_ raw: String) -> ProxyNode? {
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard text.lowercased().hasPrefix("vless://") else { return nil }
    var body = String(text.dropFirst("vless://".count))

    var name = ""
    if let hash = body.firstIndex(of: "#") {
        name = String(body[body.index(after: hash)...]).removingPercentEncoding ?? String(body[body.index(after: hash)...])
        body = String(body[..<hash])
    }

    var query = ""
    if let q = body.firstIndex(of: "?") {
        query = String(body[body.index(after: q)...])
        body = String(body[..<q])
    }

    guard let at = body.lastIndex(of: "@") else { return nil }
    let uuid = String(body[..<at])
    let hostPort = String(body[body.index(after: at)...])
    guard let colon = hostPort.lastIndex(of: ":") else { return nil }
    let address = String(hostPort[..<colon])
    guard let port = Int(hostPort[hostPort.index(after: colon)...]), port > 0 else { return nil }
    guard !uuid.isEmpty, !address.isEmpty else { return nil }

    var params: [String: String] = [:]
    for pair in query.split(separator: "&") {
        let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        if parts.count == 2 {
            let key = String(parts[0]).lowercased()
            let value = String(parts[1]).removingPercentEncoding ?? String(parts[1])
            params[key] = value
        }
    }

    let sni = params["sni"] ?? params["peer"] ?? address
    let host = params["host"] ?? sni
    let path = params["path"] ?? "/"
    let fp = params["fp"] ?? "chrome"
    let encryption = params["encryption"] ?? "none"
    let flow = params["flow"] ?? ""

    var nodeName = name
    if nodeName.trimmingCharacters(in: .whitespaces).isEmpty {
        nodeName = "\(address):\(port)"
    }

    return ProxyNode(name: nodeName, address: address, port: port, uuid: uuid, sni: sni,
                     wsPath: path, wsHost: host, fingerprint: fp, encryption: encryption, flow: flow)
}
