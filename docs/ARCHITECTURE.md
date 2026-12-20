# 架构说明

## 总览

```
┌──────────────────────────── VLESS代理.app（SwiftUI） ────────────────────────────┐
│  Views.swift ── 绑定 ── AppModel (ObservableObject)                              │
│                              │                                                   │
│                              ▼                                                   │
│                         XrayCore（Core.swift，全部静态方法，无 UI 依赖）           │
└──────────────────────────────┬───────────────────────────────────────────────────┘
                               │
        ┌──────────────────────┼──────────────────────────┐
        ▼                      ▼                          ▼
  nodes.json            config.json               Process: xray run
  节点持久化             每次连接时生成            本地 mixed 入站 127.0.0.1:10808
        │                      │                          │
        │                      │                 VLESS + WS + TLS ──► 远端节点
        │                      │
        │                      ├── networksetup 开启/关闭系统代理（HTTP/HTTPS/SOCKS5）
        │                      ├── curl -x 127.0.0.1:10808 探测与测速
        │                      └── open -a Terminal proxy-on.command（终端连接）
        │
        └── 首次连接缺少核心时：curl 下载官方 Xray-core Release → 解压到 Application Support
```

## 模块职责

| 文件 | 职责 |
|---|---|
| `Models.swift` | `ProxyNode` 数据结构；`parseVLESS(_:)` 解析分享链接（uuid / host / port / sni / ws host / path / fp / flow / 备注名） |
| `Core.swift` | `XrayCore`：`writeConfig` 生成完整 Xray 配置；`connect/disconnect` 生命周期与回滚；`setProxy` 调用 `networksetup`；`speedTest` 复用连接 3 次请求取稳态延迟；`ensureBinary` 下载核心；`prepareTerminalScript` 生成终端脚本 |
| `AppModel.swift` | `@Published` 状态（nodes / selectedID / status / speed / isTesting / busy），连接、断开、测速、终端连接、外部状态轮询、退出清理 |
| `Views.swift` | `ContentView`、`StatusPill`、`NodeRow`（自定义左滑手势）、`SwipeActionButton`、`PrimaryButton`、`SecondaryButton`、`SpeedChip`、`AddNodeSheet` 及配色 `Palette` |
| `VLESSProxyApp.swift` | `@main` App 入口；`AppDelegate` 负责退出时断开代理；`WindowDragArea` 让隐藏标题栏窗口可拖动 |
| `cli/main.swift` | 命令行调试工具，复用 `XrayCore` |
| `icon.swift` | 用 AppKit 绘制 1024px 图标，配合 `sips`/`iconutil` 生成 `.icns` |

## 连接流程（XrayCore.connect）

1. `killAll()` 结束旧核心进程（`pkill -f "xray-client/xray run"`）。
2. `writeConfig(node:)` 生成 `config.json`：
   - 入站 `mixed`：`127.0.0.1:10808`，开启 sniffing（http/tls/quic，routeOnly）
   - 出站 `proxy`：VLESS + WS + TLS（SNI、fingerprint、ALPN http/1.1、path、host）
   - 兜底 `direct` / `block`；路由将回环、私有网段直连
3. `launchProcess()` 启动 `xray run -c config.json`，日志追加到 `xray.log`（>1.5MB 先清空）。
4. `waitForPort()` 每 0.15s 探测端口，最多 4s。
5. `setProxy(true)` 对每个启用的网络服务设置 web/secure/socks 代理与绕过列表。
6. `quickProbe()` 经本地代理访问 `https://www.google.com/generate_204`，期望 204。
7. 任一步失败 / 探测失败：`setProxy(false)` + `killAll()` 完整回滚，返回 `false`。

### 断开与清理

- 应用内断开：`setProxy(false)` → `killAll()`。
- 退出应用：`AppDelegate.applicationWillTerminate` → `AppModel.shutdownCleanup()`，只要端口仍在监听或代理仍开启就执行断开。
- 进程被强制杀死（`kill -9`）时无法清理：重新打开应用操作，或在系统设置里手动关代理。

## 状态轮询

`ContentView` 每 1.5s 触发 `refreshLiveState()`，通过端口探测与当前 `status` 对齐，用于感知「终端连接」或其他外部方式启动/停止核心的情况。`busy` 为真（正在连接/断开/测速准备）时跳过轮询，避免覆盖过渡状态。

## 动画设计

- 过渡统一使用 `withAnimation(.spring(response:dampingFraction:))`，按钮按压用 `PressScaleStyle`（`configuration.isPressed` → `scaleEffect` + spring）。
- 背景两个大光斑以 7s `easeInOut.repeatForever(autoreverses:)` 缓慢漂移。
- 节点卡片选中：边框渐变、阴影、`scaleEffect(1.018)` 弹簧；对勾圆形缩放。
- 左滑：`DragGesture` 按主轴锁定（水平/垂直），卡片 1:1 跟随手指；松手结合 `predictedEndTranslation` 决定展开或回弹；操作按钮的透明度/缩放随滑动进度 `progress` 联动。
- 状态胶囊：颜色/文字随 `ConnStatus` 弹簧切换，在线圆点做 0.9s 呼吸缩放。

## 数据与权限

- 应用仅作为当前用户运行，不申请任何系统权限（无网络扩展、无 VPN 配置描述文件）。
- 修改系统代理依赖系统自带的 `/usr/sbin/networksetup`。
- 所有持久化均位于 `~/Library/Application Support/xray-client/`，详见 README。

## 已知限制

- 仅支持 VLESS + WS + TLS（暂不支持 Reality、gRPC、XHTTP、VMess、Trojan）。
- 无订阅导入、无开机自启、无菜单栏常驻。
- 系统代理为全局 HTTP/SOCKS 代理，不接管不走系统代理设置的 App（如部分终端工具、游戏）。
- 系统代理设置作用于全部启用的网络服务（Wi-Fi 与有线同时生效）。
