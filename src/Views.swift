import SwiftUI
import Combine

enum Palette {
    static let bgTop = Color(red: 0.07, green: 0.085, blue: 0.16)
    static let bgBottom = Color(red: 0.028, green: 0.038, blue: 0.085)
    static let accentA = Color(red: 0.50, green: 0.38, blue: 1.00)
    static let accentB = Color(red: 0.19, green: 0.78, blue: 1.00)
    static let green = Color(red: 0.20, green: 0.86, blue: 0.56)
    static let amber = Color(red: 1.00, green: 0.72, blue: 0.25)
    static let red = Color(red: 1.00, green: 0.36, blue: 0.44)
}

struct PressScaleStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.95
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1.0)
            .animation(.spring(response: 0.28, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

// MARK: - Root

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    // NOTE: `_foo` storage must stay internal (not private) so the synthesized memberwise
    // initializer is internal on every Swift toolchain (needed by `View(arg:)` call sites).
    var _drift = State(initialValue: false)
    private var drift: Bool {
        get { _drift.wrappedValue }
        nonmutating set { _drift.wrappedValue = newValue }
    }
    var _showAdd = State(initialValue: false)
    private var showAdd: Bool {
        get { _showAdd.wrappedValue }
        nonmutating set { _showAdd.wrappedValue = newValue }
    }

    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            background
            VStack(spacing: 14) {
                header
                listHeader
                nodeList
                footer
            }
            .padding(.horizontal, 20)
            .padding(.top, 30)
            .padding(.bottom, 20)
        }
        .frame(width: 420, height: 700)
        .preferredColorScheme(.dark)
        .onAppear {
            withAnimation(.easeInOut(duration: 7).repeatForever(autoreverses: true)) {
                drift = true
            }
            let env = ProcessInfo.processInfo.environment
            if model.nodes.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    showAdd = true
                }
            }
            if env["VLESS_AUTOCONNECT"] == "1" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                    model.connect()
                }
                if env["VLESS_AUTOSPEED"] == "1" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
                        model.checkSpeed()
                    }
                }
            }
        }
        .onReceive(timer) { _ in
            model.refreshLiveState()
        }
        .sheet(isPresented: _showAdd.projectedValue) {
            AddNodeSheet().environmentObject(model)
        }
    }

    private var background: some View {
        ZStack {
            LinearGradient(colors: [Palette.bgTop, Palette.bgBottom], startPoint: .top, endPoint: .bottom)
            Circle()
                .fill(Color(red: 0.48, green: 0.36, blue: 1.0).opacity(0.42))
                .frame(width: 320, height: 320)
                .blur(radius: 95)
                .offset(x: drift ? 130 : -150, y: drift ? -250 : -190)
            Circle()
                .fill(Color(red: 0.12, green: 0.70, blue: 1.0).opacity(0.26))
                .frame(width: 280, height: 280)
                .blur(radius: 100)
                .offset(x: drift ? -140 : 150, y: drift ? 250 : 200)
            Circle()
                .fill(Palette.green.opacity(0.10))
                .frame(width: 220, height: 220)
                .blur(radius: 90)
                .offset(x: drift ? 60 : -60, y: 300)
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("VLESS 代理")
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Xray 核心 · 127.0.0.1:10808")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.42))
            }
            Spacer()
            StatusPill(status: model.status)
        }
        .background(WindowDragArea())
        .transition(.opacity)
    }

    private var listHeader: some View {
        HStack {
            Text("节点")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.72))
            Text("\(model.nodes.count)")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.55))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.white.opacity(0.08)))
            Spacer()
            Text("左滑节点可置顶 / 删除")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.28))
            Button {
                showAdd = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.white.opacity(0.10)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            }
            .buttonStyle(PressScaleStyle(pressedScale: 0.86))
        }
    }

    private var nodeList: some View {
        ScrollView(.vertical, showsIndicators: false) {
            if model.nodes.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "square.stack.3d.up.slash")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(.white.opacity(0.30))
                    Text("暂无节点，点击右上角 + 添加 vless:// 链接")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.42))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 64)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            } else {
                VStack(spacing: 10) {
                    ForEach(model.nodes) { node in
                        NodeRow(
                            node: node,
                            selected: model.selectedID == node.id,
                            onTap: { model.select(node) },
                            onDelete: { model.delete(node) },
                            onPin: { model.pin(node) }
                        )
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.90).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Group {
                if let speed = model.speed {
                    SpeedChip(info: speed)
                        .transition(.scale(scale: 0.82).combined(with: .opacity))
                } else {
                    Text(model.statusDetail)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(model.status == .failed ? Palette.red.opacity(0.9) : .white.opacity(0.42))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .transition(.opacity)
                }
            }
            .frame(height: 26)
            .animation(.spring(response: 0.45, dampingFraction: 0.72), value: model.speed)
            .animation(.easeInOut(duration: 0.25), value: model.statusDetail)
            .animation(.easeInOut(duration: 0.3), value: model.status)

            PrimaryButton(
                title: primaryTitle,
                icon: primaryIcon,
                colors: primaryColors,
                loading: primaryLoading,
                action: {
                    if model.status == .connected { model.disconnect() } else { model.connect() }
                }
            )

            HStack(spacing: 10) {
                SecondaryButton(title: "检查连接速度", icon: "speedometer", loading: model.isTesting, disabled: model.busy || model.status != .connected) {
                    model.checkSpeed()
                }
                SecondaryButton(title: "终端连接", icon: "terminal.fill", loading: false, disabled: model.busy) {
                    model.terminalConnect()
                }
            }
        }
    }

    private var primaryTitle: String {
        switch model.status {
        case .connected: return "断开连接"
        case .connecting: return "连接中…"
        case .disconnecting: return "断开中…"
        default: return "开始连接"
        }
    }

    private var primaryIcon: String {
        switch model.status {
        case .connected, .disconnecting: return "power"
        default: return "bolt.fill"
        }
    }

    private var primaryColors: [Color] {
        switch model.status {
        case .connected, .disconnecting:
            return [Color(red: 1.0, green: 0.42, blue: 0.45), Color(red: 0.90, green: 0.22, blue: 0.40)]
        default:
            return [Palette.accentA, Palette.accentB]
        }
    }

    private var primaryLoading: Bool {
        model.status == .connecting || model.status == .disconnecting || model.busy
    }
}

// MARK: - Status pill

struct StatusPill: View {
    let status: ConnStatus
    var _pulse = State(initialValue: false)
    private var pulse: Bool {
        get { _pulse.wrappedValue }
        nonmutating set { _pulse.wrappedValue = newValue }
    }

    var body: some View {
        HStack(spacing: 7) {
            if status == .connecting || status == .disconnecting {
                ProgressView()
                    .controlSize(.mini)
                    .tint(tint)
            } else {
                Circle()
                    .fill(tint)
                    .frame(width: 8, height: 8)
                    .shadow(color: tint.opacity(0.9), radius: 5)
                    .scaleEffect(pulse ? 1.35 : 1.0)
                    .opacity(pulse ? 0.75 : 1.0)
            }
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(tint.opacity(0.13)))
        .overlay(Capsule().strokeBorder(tint.opacity(0.38), lineWidth: 1))
        .scaleEffect(status == .connected ? 1.03 : 1.0)
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: status)
        .onAppear { startPulse() }
        .onChange(of: status) { _, _ in startPulse() }
    }

    private var title: String {
        switch status {
        case .disconnected: return "未连接"
        case .connecting: return "连接中"
        case .connected: return "已连接"
        case .disconnecting: return "断开中"
        case .failed: return "连接失败"
        }
    }

    private var tint: Color {
        switch status {
        case .disconnected: return Color.white.opacity(0.62)
        case .connecting, .disconnecting: return Palette.amber
        case .connected: return Palette.green
        case .failed: return Palette.red
        }
    }

    private func startPulse() {
        pulse = false
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
            pulse = true
        }
    }
}

// MARK: - Node row with swipe actions

struct NodeRow: View {
    let node: ProxyNode
    let selected: Bool
    let onTap: () -> Void
    let onDelete: () -> Void
    let onPin: () -> Void

    var _offset = State(initialValue: CGFloat(0))
    private var offset: CGFloat {
        get { _offset.wrappedValue }
        nonmutating set { _offset.wrappedValue = newValue }
    }
    var _isOpen = State(initialValue: false)
    private var isOpen: Bool {
        get { _isOpen.wrappedValue }
        nonmutating set { _isOpen.wrappedValue = newValue }
    }
    var _axisLock = State<AxisLock?>(initialValue: nil)
    private var axisLock: AxisLock? {
        get { _axisLock.wrappedValue }
        nonmutating set { _axisLock.wrappedValue = newValue }
    }
    var _hovering = State(initialValue: false)
    private var hovering: Bool {
        get { _hovering.wrappedValue }
        nonmutating set { _hovering.wrappedValue = newValue }
    }

    private let actionWidth: CGFloat = 142
    private let rowHeight: CGFloat = 68

    enum AxisLock { case horizontal, vertical }

    private var progress: CGFloat {
        min(1, max(0, -offset / actionWidth))
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            swipeActions
            card
                .offset(x: offset)
                .gesture(dragGesture)
                .onTapGesture {
                    if isOpen {
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.74)) {
                            offset = 0
                            isOpen = false
                        }
                    } else {
                        onTap()
                    }
                }
        }
        .frame(height: rowHeight)
    }

    private var swipeActions: some View {
        HStack(spacing: 8) {
            SwipeActionButton(
                title: node.pinned ? "取消置顶" : "置顶",
                icon: node.pinned ? "pin.slash.fill" : "pin.fill",
                colors: node.pinned
                    ? [Color(white: 0.42), Color(white: 0.28)]
                    : [Color(red: 1.0, green: 0.72, blue: 0.25), Color(red: 0.97, green: 0.46, blue: 0.16)]
            ) {
                closeThen { onPin() }
            }
            SwipeActionButton(
                title: "删除",
                icon: "trash.fill",
                colors: [Color(red: 1.0, green: 0.40, blue: 0.48), Color(red: 0.86, green: 0.16, blue: 0.32)]
            ) {
                closeThen { onDelete() }
            }
        }
        .frame(width: actionWidth, height: rowHeight - 6)
        .opacity(Double(progress))
        .scaleEffect(0.75 + 0.25 * progress, anchor: .trailing)
        .offset(x: (1 - progress) * 26)
        .allowsHitTesting(isOpen)
    }

    private var card: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(LinearGradient(colors: [Palette.accentA, Palette.accentB], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 42, height: 42)
                Text(node.badge)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(node.name)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if node.pinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Palette.amber)
                    }
                }
                Text(node.endpoint)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            ZStack {
                Circle()
                    .strokeBorder(selected ? Color.clear : Color.white.opacity(0.22), lineWidth: 1.5)
                    .frame(width: 22, height: 22)
                if selected {
                    Circle()
                        .fill(LinearGradient(colors: [Palette.accentA, Palette.accentB], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 22, height: 22)
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(.white)
                }
            }
            .scaleEffect(selected ? 1.0 : 0.92)
            .animation(.spring(response: 0.35, dampingFraction: 0.55), value: selected)
        }
        .padding(.horizontal, 14)
        .frame(height: rowHeight)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(selected ? Color.white.opacity(0.13) : Color.white.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: selected
                            ? [Palette.accentA.opacity(0.95), Palette.accentB.opacity(0.95)]
                            : [Color.white.opacity(0.10), Color.white.opacity(0.04)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: selected ? 1.5 : 1
                )
        )
        .shadow(color: selected ? Palette.accentA.opacity(0.32) : Color.black.opacity(hovering ? 0.25 : 0.0), radius: selected ? 16 : 10, x: 0, y: selected ? 8 : 4)
        .scaleEffect(selected ? 1.018 : (hovering ? 1.008 : 1.0))
        .animation(.spring(response: 0.42, dampingFraction: 0.68), value: selected)
        .animation(.easeOut(duration: 0.18), value: hovering)
        .onHover { hovering = $0 }
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .local)
            .onChanged { value in
                let dx = value.translation.width
                let dy = value.translation.height
                if !isOpen {
                    if axisLock == nil {
                        if abs(dx) > abs(dy) && abs(dx) > 6 {
                            axisLock = .horizontal
                        } else if abs(dy) > abs(dx) && abs(dy) > 6 {
                            axisLock = .vertical
                        }
                    }
                    guard axisLock == .horizontal else { return }
                    offset = min(0, max(-actionWidth - 12, dx))
                } else {
                    offset = min(0, max(-actionWidth, -actionWidth + dx))
                }
            }
            .onEnded { value in
                defer { axisLock = nil }
                guard isOpen || axisLock == .horizontal else { return }
                let base: CGFloat = isOpen ? -actionWidth : 0
                let predicted = base + value.predictedEndTranslation.width
                withAnimation(.spring(response: 0.42, dampingFraction: 0.72, blendDuration: 0.15)) {
                    if predicted < -actionWidth * 0.45 {
                        offset = -actionWidth
                        isOpen = true
                    } else {
                        offset = 0
                        isOpen = false
                    }
                }
            }
    }

    private func closeThen(_ action: @escaping () -> Void) {
        withAnimation(.spring(response: 0.38, dampingFraction: 0.76)) {
            offset = 0
            isOpen = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            action()
        }
    }
}

struct SwipeActionButton: View {
    let title: String
    let icon: String
    let colors: [Color]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                Text(title)
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
            }
            .foregroundStyle(.white)
            .frame(width: 67)
            .frame(maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8)
            )
            .shadow(color: colors[0].opacity(0.35), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(PressScaleStyle(pressedScale: 0.90))
    }
}

// MARK: - Buttons

struct PrimaryButton: View {
    let title: String
    let icon: String
    let colors: [Color]
    let loading: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if loading {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.38), Color.white.opacity(0.03)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
            )
            .shadow(color: colors[0].opacity(0.5), radius: 16, x: 0, y: 8)
        }
        .buttonStyle(PressScaleStyle(pressedScale: 0.955))
        .disabled(loading)
        .animation(.easeInOut(duration: 0.35), value: colors)
    }
}

struct SecondaryButton: View {
    let title: String
    let icon: String
    let loading: Bool
    let disabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if loading {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(.white)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(Color.white.opacity(disabled ? 0.32 : 0.92))
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.white.opacity(disabled ? 0.035 : 0.085))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.white.opacity(disabled ? 0.06 : 0.15), lineWidth: 1)
            )
        }
        .buttonStyle(PressScaleStyle(pressedScale: 0.94))
        .disabled(disabled)
        .animation(.easeInOut(duration: 0.25), value: disabled)
    }
}

// MARK: - Speed chip

struct SpeedChip: View {
    let info: SpeedInfo

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: info.ok ? "gauge.with.needle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
            if info.ok {
                Text("\(Int(info.ms.rounded())) ms")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                Text("· \(info.grade)")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .opacity(0.85)
            } else {
                Text(info.grade)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
            }
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Capsule().fill(tint.opacity(0.14)))
        .overlay(Capsule().strokeBorder(tint.opacity(0.42), lineWidth: 1))
        .shadow(color: tint.opacity(0.22), radius: 8, y: 3)
    }

    private var tint: Color {
        guard info.ok else { return Palette.red }
        if info.ms < 150 { return Palette.green }
        if info.ms < 350 { return Palette.accentB }
        if info.ms < 700 { return Palette.amber }
        return Color(red: 1.0, green: 0.55, blue: 0.30)
    }
}

// MARK: - Add node sheet

struct AddNodeSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var _link = State(initialValue: "")
    private var link: String {
        get { _link.wrappedValue }
        nonmutating set { _link.wrappedValue = newValue }
    }
    var _errorText = State<String?>(initialValue: nil)
    private var errorText: String? {
        get { _errorText.wrappedValue }
        nonmutating set { _errorText.wrappedValue = newValue }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("添加 VLESS 节点")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.65))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(PressScaleStyle(pressedScale: 0.85))
            }

            Text("粘贴以 vless:// 开头的分享链接（支持 ws + tls，参数自动解析）")
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.48))

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.06))
                if link.isEmpty {
                    Text("vless://uuid@host:443?encryption=none&security=tls&sni=...&type=ws&host=...&path=%2F...#节点名称")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.28))
                        .padding(12)
                        .allowsHitTesting(false)
                }
                TextEditor(text: _link.projectedValue)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 108)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(errorText == nil ? Color.white.opacity(0.12) : Palette.red.opacity(0.7), lineWidth: 1)
            )
            .animation(.easeInOut(duration: 0.2), value: errorText)

            if let errorText {
                Text(errorText)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.red)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            HStack(spacing: 10) {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Text("取消")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.65))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                }
                .buttonStyle(PressScaleStyle(pressedScale: 0.93))

                Button {
                    if model.addNode(link: link) {
                        dismiss()
                    } else {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                            errorText = "无法解析：请确认是有效的 vless:// 分享链接"
                        }
                    }
                } label: {
                    Text("添加节点")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 9)
                        .background(
                            Capsule().fill(LinearGradient(colors: [Palette.accentA, Palette.accentB], startPoint: .leading, endPoint: .trailing))
                        )
                        .shadow(color: Palette.accentA.opacity(0.45), radius: 10, y: 4)
                }
                .buttonStyle(PressScaleStyle(pressedScale: 0.93))
            }
        }
        .padding(22)
        .frame(width: 400, height: 280)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(red: 0.085, green: 0.095, blue: 0.175))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
        .preferredColorScheme(.dark)
    }
}
