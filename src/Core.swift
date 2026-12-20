import Foundation

enum XrayCore {
    static let port = 10808
    static let mixedAddress = "127.0.0.1"

    static var appDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/xray-client", isDirectory: true)
    }
    static var xrayBinary: URL { appDir.appendingPathComponent("xray") }
    static var configURL: URL { appDir.appendingPathComponent("config.json") }
    static var logURL: URL { appDir.appendingPathComponent("xray.log") }
    static var nodesURL: URL { appDir.appendingPathComponent("nodes.json") }
    static var terminalScriptPath: String { appDir.appendingPathComponent("proxy-on.command").path }

    // MARK: - Process helper

    @discardableResult
    static func shell(_ path: String, _ args: [String]) -> (code: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do {
            try p.run()
        } catch {
            return (-1, error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }

    // MARK: - State probes

    static func portOpen() -> Bool {
        shell("/usr/bin/nc", ["-z", "-G", "1", mixedAddress, "\(port)"]).code == 0
    }

    static func proxyEnabled() -> Bool {
        let out = shell("/usr/sbin/scutil", ["--proxy"]).output
        return out.contains("HTTPEnable : 1")
    }

    static func networkServices() -> [String] {
        let out = shell("/usr/sbin/networksetup", ["-listallnetworkservices"]).output
        return out.split(separator: "\n").dropFirst()
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("*") }
    }

    // MARK: - System proxy

    static func setProxy(_ on: Bool) {
        for svc in networkServices() {
            if on {
                shell("/usr/sbin/networksetup", ["-setwebproxy", svc, mixedAddress, "\(port)"])
                shell("/usr/sbin/networksetup", ["-setsecurewebproxy", svc, mixedAddress, "\(port)"])
                shell("/usr/sbin/networksetup", ["-setsocksfirewallproxy", svc, mixedAddress, "\(port)"])
                shell("/usr/sbin/networksetup", ["-setproxybypassdomains", svc, "*.local", "169.254/16", "localhost", "127.0.0.1", "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"])
            } else {
                shell("/usr/sbin/networksetup", ["-setwebproxystate", svc, "off"])
                shell("/usr/sbin/networksetup", ["-setsecurewebproxystate", svc, "off"])
                shell("/usr/sbin/networksetup", ["-setsocksfirewallproxystate", svc, "off"])
            }
        }
    }

    // MARK: - Nodes persistence

    static func loadNodes() -> [ProxyNode]? {
        guard let data = try? Data(contentsOf: nodesURL) else { return nil }
        return try? JSONDecoder().decode([ProxyNode].self, from: data)
    }

    // MARK: - Xray core binary (downloaded on demand, not bundled in the repo)

    static let xrayVersion = "v26.11.9"

    static var binaryReady: Bool {
        FileManager.default.isExecutableFile(atPath: xrayBinary.path)
    }

    static var coreDownloadURL: String {
        #if arch(x86_64)
        let asset = "Xray-macos-64.zip"
        #else
        let asset = "Xray-macos-arm64-v8a.zip"
        #endif
        return "https://github.com/XTLS/Xray-core/releases/download/\(xrayVersion)/\(asset)"
    }

    /// Downloads the official Xray-core release into Application Support when missing.
    @discardableResult
    static func ensureBinary() -> Bool {
        if binaryReady { return true }
        let fm = FileManager.default
        let tmpDir = fm.temporaryDirectory.appendingPathComponent("vless-xray-\(UUID().uuidString)")
        let zipPath = tmpDir.appendingPathComponent("xray.zip").path
        let outDir = tmpDir.appendingPathComponent("out")
        defer { try? fm.removeItem(at: tmpDir) }

        do {
            try fm.createDirectory(at: appDir, withIntermediateDirectories: true)
            try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        } catch {
            return false
        }

        // Flaky networks are common; retry with HTTP range resume so partial downloads continue.
        let dl = shell("/usr/bin/curl", [
            "-fL", "-C", "-", "--retry", "8", "--retry-all-errors", "--retry-delay", "1",
            "--connect-timeout", "20", "-m", "900", "-o", zipPath, coreDownloadURL
        ])
        guard dl.code == 0 else { return false }

        let unzip = shell("/usr/bin/unzip", ["-o", "-q", zipPath, "-d", outDir.path])
        guard unzip.code == 0 else { return false }

        for name in ["xray", "geoip.dat", "geosite.dat"] {
            let src = outDir.appendingPathComponent(name)
            let dst = appDir.appendingPathComponent(name)
            guard fm.fileExists(atPath: src.path) else { continue }
            try? fm.removeItem(at: dst)
            do { try fm.copyItem(at: src, to: dst) } catch { return false }
        }
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: xrayBinary.path)
        return binaryReady
    }

    // MARK: - Config generation

    static func writeConfig(node: ProxyNode) -> Bool {
        let tls: [String: Any] = [
            "serverName": node.sni,
            "fingerprint": node.fingerprint,
            "allowInsecure": false,
            "alpn": ["http/1.1"]
        ]
        let ws: [String: Any] = [
            "path": node.wsPath,
            "host": node.wsHost
        ]
        let user: [String: Any] = [
            "id": node.uuid,
            "encryption": node.encryption,
            "flow": node.flow
        ]
        let vnext: [String: Any] = [
            "address": node.address,
            "port": node.port,
            "users": [user]
        ]
        let proxy: [String: Any] = [
            "tag": "proxy",
            "protocol": "vless",
            "settings": ["vnext": [vnext]],
            "streamSettings": [
                "network": "ws",
                "security": "tls",
                "tlsSettings": tls,
                "wsSettings": ws
            ]
        ]
        let inbound: [String: Any] = [
            "tag": "mixed-in",
            "listen": mixedAddress,
            "port": port,
            "protocol": "mixed",
            "settings": ["auth": "noauth", "udp": true],
            "sniffing": ["enabled": true, "destOverride": ["http", "tls", "quic"], "routeOnly": true]
        ]
        let config: [String: Any] = [
            "log": ["loglevel": "warning", "access": "none"],
            "inbounds": [inbound],
            "outbounds": [
                proxy,
                ["tag": "direct", "protocol": "freedom"],
                ["tag": "block", "protocol": "blackhole"]
            ],
            "routing": [
                "domainStrategy": "AsIs",
                "rules": [[
                    "type": "field",
                    "ip": ["127.0.0.0/8", "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "169.254.0.0/16", "::1/128", "fc00::/7", "fe80::/10"],
                    "outboundTag": "direct"
                ]]
            ]
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys]) else { return false }
        do {
            try FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
            try data.write(to: configURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    // MARK: - Core lifecycle

    /// Older builds installed a LaunchAgent (`com.xray.client`, KeepAlive=true) to auto-start the core.
    /// If it is loaded, launchd resurrects xray ~10 s after we kill it, making "断开连接" look like a reconnect.
    /// Always unload and remove it so this app is the single owner of the core process.
    static func removeLegacyLaunchAgent() {
        let fm = FileManager.default
        let plist = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/com.xray.client.plist")
        guard fm.fileExists(atPath: plist.path) else { return }
        shell("/bin/launchctl", ["bootout", "gui/\(getuid())", plist.path])
        try? fm.removeItem(at: plist)
    }

    static func killAll() {
        removeLegacyLaunchAgent()
        shell("/usr/bin/pkill", ["-f", "xray-client/xray run"])
        Thread.sleep(forTimeInterval: 0.3)
        if portOpen() {
            // Still alive (ignore SIGTERM): force kill and wait briefly.
            shell("/usr/bin/pkill", ["-9", "-f", "xray-client/xray run"])
            for _ in 0..<6 where portOpen() {
                Thread.sleep(forTimeInterval: 0.1)
            }
        }
    }

    @discardableResult
    static func launchProcess() -> Bool {
        let fm = FileManager.default
        if let attrs = try? fm.attributesOfItem(atPath: logURL.path), let size = attrs[.size] as? NSNumber, size.intValue > 1_500_000 {
            try? fm.removeItem(at: logURL)
        }
        if !fm.fileExists(atPath: logURL.path) {
            fm.createFile(atPath: logURL.path, contents: nil)
        }
        guard let handle = FileHandle(forWritingAtPath: logURL.path) else { return false }
        handle.seekToEndOfFile()

        let p = Process()
        p.executableURL = xrayBinary
        p.arguments = ["run", "-c", configURL.path]
        p.currentDirectoryURL = appDir
        p.standardOutput = handle
        p.standardError = handle
        do {
            try p.run()
        } catch {
            return false
        }
        return p.isRunning
    }

    static func waitForPort(timeout: TimeInterval = 4.0) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if portOpen() { return true }
            Thread.sleep(forTimeInterval: 0.15)
        }
        return portOpen()
    }

    /// Full connect pipeline: write config -> launch -> wait port -> enable proxy -> probe.
    /// Rolls back completely on failure.
    static func connect(node: ProxyNode) -> Bool {
        killAll()
        guard writeConfig(node: node) else { return false }
        guard launchProcess(), waitForPort() else {
            killAll()
            return false
        }
        setProxy(true)
        let probe = quickProbe()
        if !probe.ok {
            setProxy(false)
            killAll()
            return false
        }
        return true
    }

    static func disconnect() {
        setProxy(false)
        killAll()
    }

    // MARK: - Speed

    /// Returns (ok, totalSeconds). Talks to Google's 204 endpoint through the local proxy.
    static func probeOnce() -> (ok: Bool, seconds: Double) {
        let r = shell("/usr/bin/curl", [
            "-sS", "-m", "10",
            "-x", "http://\(mixedAddress):\(port)",
            "-o", "/dev/null",
            "-w", "%{http_code} %{time_total}",
            "https://www.google.com/generate_204"
        ])
        let parts = r.output.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ")
        guard parts.count == 2, parts[0] == "204", let t = Double(parts[1]), r.code == 0 else {
            return (false, 0)
        }
        return (true, t)
    }

    static func quickProbe() -> (ok: Bool, seconds: Double) {
        probeOnce()
    }

    /// Measures steady-state latency the way mobile clients report it:
    /// one curl process issues 3 sequential requests over ONE reused proxy tunnel.
    /// The first request includes TCP + TLS + WS handshakes (cold start), so only the
    /// 2nd and 3rd samples (connection reused) reflect the real round-trip latency.
    static func speedTest() -> (ok: Bool, samples: [Double]) {
        let url = "https://www.google.com/generate_204"
        let r = shell("/usr/bin/curl", [
            "-sS", "-m", "20",
            "-x", "http://\(mixedAddress):\(port)",
            "-o", "/dev/null", "-o", "/dev/null", "-o", "/dev/null",
            "-w", "%{http_code} %{time_total}\n",
            url, url, url
        ])
        guard r.code == 0 else { return (false, []) }
        let lines = r.output.split(separator: "\n").map(String.init)
        guard lines.count == 3 else { return (false, []) }
        var all: [Double] = []
        for line in lines {
            let parts = line.split(separator: " ")
            guard parts.count == 2, parts[0] == "204", let t = Double(parts[1]) else { return (false, []) }
            all.append(t)
        }
        return (true, Array(all.dropFirst()))
    }

    // MARK: - Terminal connect

    static let terminalScriptContent = """
    #!/bin/zsh
    # Generated by VLESS 代理 · connects the currently selected node in Terminal.
    APP_DIR="$HOME/Library/Application Support/xray-client"
    PORT=10808

    echo "==> 1/3 启动 Xray 核心..."
    if ! pgrep -f "xray-client/xray run" >/dev/null 2>&1; then
      nohup "$APP_DIR/xray" run -c "$APP_DIR/config.json" >> "$APP_DIR/xray.log" 2>&1 &
      disown
    fi

    for i in {1..20}; do
      nc -z 127.0.0.1 $PORT >/dev/null 2>&1 && break
      sleep 0.5
    done
    if ! nc -z 127.0.0.1 $PORT >/dev/null 2>&1; then
      echo "!!! Xray 未启动，请查看日志: $APP_DIR/xray.log"
      exit 1
    fi
    echo "    Xray 已监听 127.0.0.1:$PORT (HTTP + SOCKS5 混合端口)"

    echo "==> 2/3 设置系统代理..."
    for svc in $(networksetup -listallnetworkservices | tail -n +2 | sed 's/^\\*//'); do
      networksetup -setwebproxy "$svc" 127.0.0.1 $PORT >/dev/null 2>&1
      networksetup -setsecurewebproxy "$svc" 127.0.0.1 $PORT >/dev/null 2>&1
      networksetup -setsocksfirewallproxy "$svc" 127.0.0.1 $PORT >/dev/null 2>&1
      networksetup -setproxybypassdomains "$svc" "*.local" "169.254/16" "localhost" "127.0.0.1" "10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16" >/dev/null 2>&1
    done
    echo "    系统代理已开启 (HTTP / HTTPS / SOCKS5 -> 127.0.0.1:$PORT)"

    echo "==> 3/3 连通性测试..."
    code=$(curl -sS -m 12 -x http://127.0.0.1:$PORT --noproxy '' -o /dev/null -w "%{http_code}" https://www.google.com/generate_204 2>/dev/null)
    if [ "$code" = "204" ]; then
      echo "    ✅ 代理工作正常 (google generate_204 -> 204)"
    else
      echo "    ⚠️  测试返回: $code （节点可能暂时不可用，可稍后重试）"
    fi
    echo ""
    echo "关闭代理可退出本应用，或重新在应用内点击断开连接。"
    """

    /// Writes the node config and the CLI connect script so the Terminal button works on a fresh install.
    static func prepareTerminalScript(node: ProxyNode) -> Bool {
        let fm = FileManager.default
        guard writeConfig(node: node) else { return false }
        do {
            try fm.createDirectory(at: appDir, withIntermediateDirectories: true)
            try terminalScriptContent.write(toFile: terminalScriptPath, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: terminalScriptPath)
            return true
        } catch {
            return false
        }
    }

    static func openInTerminal() {
        shell("/usr/bin/open", ["-a", "Terminal", terminalScriptPath])
    }
}
