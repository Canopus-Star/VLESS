import Foundation

// Headless self-test driver, reuses the exact same XrayCore logic as the app.
// usage: vlcli connect|speed|status|off|add <link>

let args = CommandLine.arguments
let mode = args.count > 1 ? args[1] : "status"

func loadFirstNode() -> ProxyNode? {
    XrayCore.loadNodes()?.first
}

switch mode {
case "connect":
    guard let node = loadFirstNode() else { print("no node"); exit(1) }
    let ok = XrayCore.connect(node: node)
    print("connect=\(ok) port=\(XrayCore.portOpen()) proxy=\(XrayCore.proxyEnabled())")
    exit(ok ? 0 : 1)
case "speed":
    let r = XrayCore.speedTest()
    print("speed ok=\(r.ok) samples=\(r.samples)")
    exit(r.ok ? 0 : 1)
case "status":
    print("port=\(XrayCore.portOpen()) proxy=\(XrayCore.proxyEnabled())")
case "off":
    XrayCore.disconnect()
    print("disconnected port=\(XrayCore.portOpen()) proxy=\(XrayCore.proxyEnabled())")
case "install-core":
    let ok = XrayCore.ensureBinary()
    print("binaryReady=\(ok) path=\(XrayCore.xrayBinary.path)")
    exit(ok ? 0 : 1)
case "prepare-terminal":
    guard let node = loadFirstNode() else { print("no node"); exit(1) }
    let ok = XrayCore.prepareTerminalScript(node: node)
    print("prepared=\(ok) path=\(XrayCore.terminalScriptPath)")
    exit(ok ? 0 : 1)
case "core-url":
    print(XrayCore.coreDownloadURL)
case "parse":
    if args.count > 2, let n = parseVLESS(args[2]) {
        print(n.name, n.address, n.port, n.uuid, n.sni, n.wsHost, n.wsPath, n.fingerprint, n.badge)
    } else { print("parse failed") }
default:
    print("unknown mode")
}
