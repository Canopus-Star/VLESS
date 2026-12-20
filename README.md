# VLESS 代理 · macOS

一个用 SwiftUI 写的原生 macOS VLESS 客户端：界面简洁、开箱即用，专注 **VLESS + WebSocket + TLS** 节点，底层直接驱动官方 [Xray-core](https://github.com/XTLS/Xray-core)。

> 仓库不包含任何节点信息，也不捆绑 Xray 二进制。克隆后自行添加你的 `vless://` 链接即可使用；首次连接时应用会自动从 Xray 官方 GitHub Release 下载核心（约 15 MB）到本机。

![app screenshot](assets/screenshot.png)

## 特性

- **原生 SwiftUI 界面**：暗色毛玻璃风格，缓慢流动的渐变背景，深色模式适配
- **一键连接**：选中节点 → 点「开始连接」→ 自动写入配置、启动 Xray 核心、打开系统代理（HTTP / HTTPS / SOCKS5 → `127.0.0.1:10808`）
- **失败自动回滚**：节点握手失败时自动关闭系统代理并清理进程，不会把网络卡死
- **多节点管理**：卡片列表展示，点选即切换目标节点
- **左滑操作**：在节点上向左滑动，露出「置顶 / 取消置顶」和「删除」按钮
- **添加节点**：点右上角 `+`，粘贴 `vless://` 分享链接即可解析入列（支持 `ws + tls`、`sni`、`host`、`path`、`fp`、`flow`）
- **检查连接速度**：单条复用隧道连续访问 3 次 `generate_204`，剔除首次冷启动握手耗时，按后两次稳态延迟取平均并分档（极速 / 流畅 / 一般 / 较慢），与手机端显示的延迟口径一致
- **终端连接**：打开「终端」窗口以命令行脚本方式连接，与应用内连接等效
- **弹簧动画**：按钮按压回弹、选中卡片发光放大、状态胶囊过渡、胶囊滑入、节点删除飞移等全程 spring 动画
- **退出即清理**：关闭应用（⌘Q 或红叉）自动断开系统代理并结束 Xray 进程
- **通用二进制**：同时支持 Apple Silicon 与 Intel Mac（macOS 14+）
- **零依赖构建**：只需 Xcode Command Line Tools，不需要 Xcode 工程文件

## 环境要求

| 项目 | 要求 |
|---|---|
| 系统 | macOS 14 Sonoma 或更新版本 |
| 芯片 | Apple Silicon 或 Intel（通用二进制） |
| 编译 | Xcode Command Line Tools（`xcode-select --install`） |
| 网络 | 首次连接需能访问 GitHub 以获取 Xray-core；日常使用不需要 |

## 快速开始

```bash
git clone https://github.com/Canopus-Star/VLESS.git
cd VLESS
make install          # 编译并安装到 /Applications（无权限时自动改为 ~/Applications）
```

或者分步执行：

```bash
./scripts/build.sh    # 产出 dist/VLESS代理.app
open "dist/VLESS代理.app"
```

### 使用步骤

1. 打开 **VLESS代理**。首次启动且列表为空时会自动弹出添加节点窗口；也可以随时点右上角 **+**。
2. 粘贴你的节点链接，例如：

   ```text
   vless://<uuid>@<host>:443?encryption=none&security=tls&sni=<sni>&fp=chrome&type=ws&host=<ws-host>&path=%2Fws-xxxx#节点名称
   ```

   点「添加节点」。应用会解析出 `uuid / 地址 / 端口 / SNI / WS Host / WS Path / 指纹` 并保存到本机。
3. 在列表中点击选中节点（出现渐变色对勾）。
4. 点「开始连接」。首次会显示「正在下载 Xray 核心」；随后状态变为绿色「已连接」，系统代理自动生效。
5. 需要测速时点「检查连接速度」；需要断开时点红色「断开连接」或直接退出应用。

> 若 macOS 提示应用来自未识别开发者：右键点击 `VLESS代理.app` → 打开（只需一次）。本应用为本地 ad-hoc 签名。

## 界面说明

| 元素 | 位置 | 作用 |
|---|---|---|
| 状态胶囊 | 右上角 | 未连接 / 连接中 / 已连接 / 连接失败 |
| 节点卡片 | 中部列表 | 点击选中；**向左滑动**露出置顶 / 删除 |
| `+` | 节点标题右侧 | 添加新的 VLESS 节点（推荐先复制链接） |
| 开始连接 / 断开连接 | 底部主按钮 | 渐变大按钮，状态切换时颜色与文案平滑过渡 |
| 检查连接速度 | 底部左 | 已连接时可用，结果以胶囊显示延迟与评级 |
| 终端连接 | 底部右 | 调用 `Terminal` 执行 CLI 脚本完成连接 |

## 支持的节点链接

目前支持 **VLESS + WebSocket + TLS**，解析以下查询参数：

| 参数 | 说明 | 默认值 |
|---|---|---|
| `encryption` | `none` | `none` |
| `security` | `tls` | `tls` |
| `sni` / `peer` | SNI | 节点地址 |
| `fp` | uTLS 指纹（如 `chrome`） | `chrome` |
| `type` | `ws` | `ws` |
| `host` | WebSocket Host | SNI |
| `path` | WebSocket Path（URL 编码） | `/` |
| `flow` | 留空 | 空 |

链接中的 `#注释` 会作为节点显示名称；名称前缀（如下划线前两位）会作为卡片左侧徽标。

## 工作原理

```
SwiftUI App
   │  写 nodes.json / 生成 config.json
   ▼
Xray-core（本地 mixed 入站 127.0.0.1:10808，VLESS+WS+TLS 出站）
   │
   ├─ networksetup 设置系统代理（HTTP / HTTPS / SOCKS5）
   ├─ 私有/局域网地址直连（freedom）其余走代理
   └─ curl -x 127.0.0.1:10808 测速 / 探测连通性
```

- 核心只监听 `127.0.0.1:10808`，不对外暴露端口。
- 系统代理通过 `networksetup` 作用于所有启用的网络服务，`localhost / 私有网段 / *.local` 自动绕过。
- 连接失败或退出应用时会恢复系统代理并结束后台核心进程。

## 项目结构

```
.
├── Makefile                 常用命令（app / install / run / icon / test / zip / clean）
├── assets/
│   ├── AppIcon.icns         应用图标
│   └── screenshot.png       README 截图
├── docs/
│   └── ARCHITECTURE.md      架构与数据流说明
├── resources/Info.plist     .app 元数据
├── scripts/
│   ├── build.sh             通用二进制编译 + 打包 + ad-hoc 签名
│   └── install.sh           安装到 /Applications（或 ~/Applications）
├── src/
│   ├── Models.swift         ProxyNode 模型、vless:// 链接解析
│   ├── Core.swift           Xray 核心管理、配置生成、系统代理、测速、核心自动下载
│   ├── AppModel.swift       界面状态与业务编排（ObservableObject）
│   ├── Views.swift          全部 SwiftUI 视图与动画
│   ├── VLESSProxyApp.swift  @main 入口、窗口配置、退出清理
│   ├── icon.swift           用代码绘制 AppIcon（make icon）
│   └── cli/main.swift       无界面调试/自测工具 vlcli
└── .github/workflows/build.yml  CI：构建与发布产物
```

## 开发与调试

```bash
make app          # 构建 dist/VLESS代理.app（arm64 + x86_64）
make test         # 仅验证 VLESS 链接解析（无需网络）
make cli          # 构建 build/vlcli 调试工具
make icon         # 重新生成 assets/AppIcon.icns
make zip          # 打可分发的 zip 包
make clean        # 清理构建产物
```

`build/vlcli` 复用与应用完全相同的核心逻辑，可在无界面环境下自测（需要已有节点配置）：

```bash
./build/vlcli status        # 端口 / 系统代理状态
./build/vlcli install-core  # 等价于首次连接时自动下载 Xray 核心
./build/vlcli connect       # 用 nodes.json 中第一个节点连接
./build/vlcli speed         # 经本地代理测速
./build/vlcli off           # 关闭系统代理并结束核心
./build/vlcli parse 'vless://...'   # 仅解析链接并打印字段
```

应用内置两个调试环境变量，方便自动化验证界面：

| 变量 | 作用 |
|---|---|
| `VLESS_AUTOCONNECT=1` | 启动 0.9 秒后自动点击「开始连接」 |
| `VLESS_AUTOSPEED=1` | 自动连接 5 秒后触发一次测速 |

## 本机数据位置

| 路径 | 内容 |
|---|---|
| `~/Library/Application Support/xray-client/nodes.json` | 你添加的节点（含 UUID，请勿分享给他人） |
| `~/Library/Application Support/xray-client/config.json` | 每次连接时生成的 Xray 配置 |
| `~/Library/Application Support/xray-client/xray` | 自动下载的 Xray-core 可执行文件 |
| `~/Library/Application Support/xray-client/xray.log` | 核心运行日志（超过 1.5 MB 自动清空） |
| `~/Library/Application Support/xray-client/proxy-on.command` 等 | 供「终端连接」调用的命令行脚本与核心同目录部署 |
| `~/Library/Application Support/xray-client/geoip.dat`、`geosite.dat` | 与核心一同下载的 Geo 数据 |

> 卸载应用不会自动删除上述「内核运行目录」，如需彻底清除请手动删除 `~/Library/Application Support/xray-client`。

## 常见问题

**Q：点「开始连接」提示连接失败？**
A：说明节点当前不可达，或 TLS 握手被所在运营商重置（移动网络尤其常见，可换电信/联通网络或换节点测试）。应用已自动回滚代理设置，不会影响正常上网。可点「终端连接」或查看 `xray.log` 中的 `connection reset by peer` 确认。

**Q：能加入普通 VMess / Trojan / Reality 节点吗？**
A：当前版本只解析 VLESS + WS + TLS 链接；其他协议会提示解析失败。欢迎提交 PR 扩展 `parseVLESS` 与 `writeConfig`。

**Q：为什么首次连接要下载东西？**
A：仓库按开源惯例不提交第三方二进制，Xray-core 由应用从官方 Release 直接下载到本机，版本固定见 `src/Core.swift` 的 `xrayVersion`。

**Q：系统代理会不会影响局域网 / 内网访问？**
A：不会，`localhost`、`127.0.0.1`、`*.local`、`10/8`、`172.16/12`、`192.168/16`、`169.254/16` 已写入绕过列表，Xray 路由对这些地址也直接放行。

**Q：应用崩溃或强制结束导致上不了网？**
A：系统代理仍指向未监听的本地端口。重新打开应用点击连接/断开即可恢复；或在「系统设置 → 网络 → 代理」中手动关闭全部代理。

**Q：Intel Mac 能用吗？**
A：可以，构建产物为 `arm64 + x86_64` 通用二进制（见 `scripts/build.sh`）。

## 参与贡献

欢迎 Issue 与 PR，请先阅读 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 免责声明

本项目仅提供客户端工具，不提供、不托管任何代理节点或服务器。请遵守所在国家/地区的法律法规，仅将本软件用于合法用途；使用任何第三方节点产生的风险与责任由使用者自行承担。

## 许可证

[MIT](LICENSE) © VLESS Proxy contributors

[![GitHub](https://img.shields.io/badge/GitHub-Canopus--Star%2FVLESS-181717?logo=github&logoColor=white)](https://github.com/Canopus-Star/VLESS)
