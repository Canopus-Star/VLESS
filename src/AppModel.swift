import Foundation
import SwiftUI
import Combine

enum ConnStatus: Equatable {
    case disconnected
    case connecting
    case connected
    case disconnecting
    case failed
}

struct SpeedInfo: Equatable {
    let ok: Bool
    let ms: Double
    let grade: String
}

final class AppModel: ObservableObject {
    @Published var nodes: [ProxyNode] = []
    @Published var selectedID: UUID?
    @Published var status: ConnStatus = .disconnected
    @Published var statusDetail: String = "未连接 · 系统代理已关闭"
    @Published var speed: SpeedInfo?
    @Published var isTesting: Bool = false
    @Published var busy: Bool = false

    private let selectionKey = "vless.selectedNodeID"
    private var cancellables = Set<AnyCancellable>()

    var selectedNode: ProxyNode? {
        nodes.first { $0.id == selectedID } ?? nodes.first
    }

    // MARK: - Init / persistence

    init() {
        // Clean up legacy launchd auto-start (old builds) so "断开连接" is final.
        XrayCore.removeLegacyLaunchAgent()
        Thread.sleep(forTimeInterval: 0.2)
        if let saved = XrayCore.loadNodes() {
            nodes = saved
        }
        if let savedString = UserDefaults.standard.string(forKey: selectionKey), let savedUUID = UUID(uuidString: savedString),
           nodes.contains(where: { $0.id == savedUUID }) {
            selectedID = savedUUID
        } else {
            selectedID = nodes.first?.id
        }
        if XrayCore.portOpen() { status = .connected }
    }

    func saveNodes() {
        if let data = try? JSONEncoder().encode(nodes) {
            try? FileManager.default.createDirectory(at: XrayCore.appDir, withIntermediateDirectories: true)
            try? data.write(to: XrayCore.nodesURL, options: .atomic)
        }
        if let id = selectedID {
            UserDefaults.standard.set(id.uuidString, forKey: selectionKey)
        }
    }

    // MARK: - Node operations

    func select(_ node: ProxyNode) {
        withAnimation(.spring(response: 0.36, dampingFraction: 0.72)) {
            selectedID = node.id
        }
        saveNodes()
    }

    func addNode(link: String) -> Bool {
        guard let node = parseVLESS(link) else { return false }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
            if let index = nodes.firstIndex(where: { !$0.pinned }) {
                nodes.insert(node, at: index)
            } else {
                nodes.append(node)
            }
            selectedID = node.id
        }
        saveNodes()
        return true
    }

    func delete(_ node: ProxyNode) {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.76)) {
            nodes.removeAll { $0.id == node.id }
            if selectedID == node.id {
                selectedID = nodes.first?.id
            }
        }
        saveNodes()
    }

    func pin(_ node: ProxyNode) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.68)) {
            guard let index = nodes.firstIndex(where: { $0.id == node.id }) else { return }
            if nodes[index].pinned {
                nodes[index].pinned = false
            } else {
                var moved = nodes.remove(at: index)
                moved.pinned = true
                nodes.insert(moved, at: 0)
            }
        }
        saveNodes()
    }

    // MARK: - Connection

    func connect() {
        guard !busy else { return }
        guard let node = selectedNode else {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                status = .failed
                statusDetail = "请先添加或选择一个节点"
            }
            return
        }
        busy = true
        withAnimation(.spring(response: 0.4, dampingFraction: 0.78)) {
            status = .connecting
            statusDetail = "正在连接 \(node.name)…"
            speed = nil
        }
        DispatchQueue.global(qos: .userInitiated).async {
            if !XrayCore.binaryReady {
                DispatchQueue.main.async {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        self.statusDetail = "首次连接：正在下载 Xray 核心（约 15 MB）…"
                    }
                }
                if !XrayCore.ensureBinary() {
                    DispatchQueue.main.async {
                        self.busy = false
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) {
                            self.status = .failed
                            self.statusDetail = "Xray 核心下载失败，请检查网络后重试"
                        }
                    }
                    return
                }
            }
            let ok = XrayCore.connect(node: node)
            DispatchQueue.main.async {
                self.busy = false
                withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) {
                    if ok {
                        self.status = .connected
                        self.statusDetail = "已连接 · 流量经节点 \(node.endpoint) 转发"
                    } else {
                        self.status = .failed
                        self.statusDetail = "连接失败：节点无响应或被当前网络拦截"
                    }
                }
            }
        }
    }

    func disconnect() {
        guard !busy else { return }
        busy = true
        withAnimation(.spring(response: 0.4, dampingFraction: 0.78)) {
            status = .disconnecting
            statusDetail = "正在断开…"
        }
        DispatchQueue.global(qos: .userInitiated).async {
            XrayCore.disconnect()
            DispatchQueue.main.async {
                self.busy = false
                withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) {
                    self.status = .disconnected
                    self.statusDetail = "未连接 · 系统代理已关闭"
                    self.speed = nil
                }
            }
        }
    }

    // MARK: - Speed test

    func checkSpeed() {
        guard !isTesting, status == .connected else { return }
        isTesting = true
        withAnimation(.easeOut(duration: 0.2)) { speed = nil }
        DispatchQueue.global(qos: .userInitiated).async {
            let result = XrayCore.speedTest()
            DispatchQueue.main.async {
                self.isTesting = false
                withAnimation(.spring(response: 0.5, dampingFraction: 0.62)) {
                    if result.ok {
                        let avg = result.samples.reduce(0, +) / Double(result.samples.count) * 1000.0
                        self.speed = SpeedInfo(ok: true, ms: avg, grade: self.grade(for: avg))
                    } else {
                        self.speed = SpeedInfo(ok: false, ms: 0, grade: "测速失败")
                    }
                }
            }
        }
    }

    private func grade(for ms: Double) -> String {
        switch ms {
        case ..<150: return "极速"
        case ..<350: return "流畅"
        case ..<700: return "一般"
        default: return "较慢"
        }
    }

    // MARK: - Terminal connect

    func terminalConnect() {
        guard !busy else { return }
        guard let node = selectedNode else {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
                status = .failed
                statusDetail = "请先添加或选择一个节点"
            }
            return
        }
        busy = true
        withAnimation(.spring(response: 0.4, dampingFraction: 0.78)) {
            status = .connecting
            statusDetail = "正在终端中执行连接脚本…"
            speed = nil
        }
        DispatchQueue.global(qos: .userInitiated).async {
            if !XrayCore.binaryReady {
                _ = XrayCore.ensureBinary()
            }
            let prepared = XrayCore.prepareTerminalScript(node: node)
            DispatchQueue.main.async {
                guard prepared else {
                    self.busy = false
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) {
                        self.status = .failed
                        self.statusDetail = "无法准备终端连接脚本，请检查权限"
                    }
                    return
                }
                XrayCore.openInTerminal()
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) {
                    self.busy = false
                    let open = XrayCore.portOpen()
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.72)) {
                        if open {
                            self.status = .connected
                            self.statusDetail = XrayCore.proxyEnabled() ? "已连接 · 终端脚本已启用系统代理" : "核心已启动 · 请在终端中确认结果"
                        } else {
                            self.status = .failed
                            self.statusDetail = "终端连接未完成，请查看终端窗口输出"
                        }
                    }
                }
            }
        }
    }

    // MARK: - External state sync

    func refreshLiveState() {
        guard !busy else { return }
        let open = XrayCore.portOpen()
        if open && status != .connected {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
                status = .connected
                statusDetail = "已连接 · 核心运行中"
            }
        } else if !open && status == .connected {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
                status = .disconnected
                statusDetail = "连接已断开 · 系统代理已关闭"
                speed = nil
            }
        }
    }

    /// Called when the app is about to quit: never leave the system pointing at a dead port.
    func shutdownCleanup() {
        if XrayCore.portOpen() || XrayCore.proxyEnabled() {
            XrayCore.disconnect()
        }
    }
}
