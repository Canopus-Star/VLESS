# 贡献指南

感谢你愿意改进 VLESS 代理！提交 Issue 或 PR 前请阅读以下约定。

## 开发环境

- macOS 14+，安装 Xcode Command Line Tools：`xcode-select --install`
- 无需 Xcode 工程文件，直接 `make app` 即可产出 `dist/VLESS代理.app`

## 常见开发流程

```bash
make app      # 构建通用二进制（arm64 + x86_64）
make run      # 构建并启动
make test     # 解析器冒烟测试（不联网）
make cli      # 构建 build/vlcli 调试工具
make icon     # 修改 src/icon.swift 后重新生成图标
make clean
```

**调试提示**：如果连接后想验证核心状态，可以看 `~/Library/Application Support/xray-client/xray.log`；命令行工具 `build/vlcli status|connect|speed|off|install-core` 与 GUI 共用同一套 `XrayCore` 逻辑。

### 关于 Swift 宏

旧版/部分命令行环境下 SwiftUI 的 `@State` 宏可能因 `swift-plugin-server` 问题无法编译，因此本项目在 `Views.swift` 中统一使用显式 `State(initialValue:)` 包装 + 计算属性（`_foo` / `foo`）的写法，**请不要改回 `@State`**，否则在纯 `swiftc` 构建下可能失败。

## 提交 PR

1. Fork 并创建分支（如 `feat/trojan-support`、`fix/xxx`）。
2. 保持改动聚焦，说明动机与实现；界面改动请附截图/GIF。
3. 确保 `make test` 与 `make app` 通过。
4. 不要在代码、配置或示例中提交真实节点 UUID、服务器地址、订阅链接等隐私信息。
5. 遵循现有代码风格：Swift 5 语法模式、中文界面文案、无第三方依赖。

## 想要的功能方向

- 支持更多协议 / 传输：VMess、Trojan、VLESS + Reality、XHTTP、gRPC
- 订阅链接导入与多节点批量更新
- 延迟测速结果直接显示在节点卡片上
- 导出/导入节点配置、菜单栏模式
- 更完善的国际化（英文界面）

## 安全问题

如果发现涉及系统代理篡改、命令注入、配置泄露等安全问题，请勿公开提交 Issue，先通过仓库主页联系方式私下告知维护者。

## 许可

贡献的代码将按 [MIT License](LICENSE) 发布。
