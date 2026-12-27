# Codex Pulse

在 Mac 菜单栏查看 Codex 本周还剩多少额度，打开主面板查看生成速度、缓存命中率和推理用量。桌面小组件可以显示最近 24 小时的变化。

Codex Pulse 是独立开发的非官方工具。应用在本机读取已有记录，无需 API 密钥，也不会为刷新面板向模型发送请求。

<p align="center">
  <img src="docs/dashboard.png" width="678" alt="Codex Pulse 主面板，显示周额度变化、近期请求与历史基线对照">
</p>

## 从源码运行

当前构建脚本面向 **Apple Silicon 和 macOS 14 或更高版本**。请先安装完整的 Xcode，确认 `xcodebuild -version` 和 `/usr/bin/python3 --version` 可以运行。

```sh
git clone https://github.com/guruikangalex/CodexPulse.git
cd CodexPulse/CodexPulse
./build.sh
open "Codex Pulse.app"
```

若要读取 `.jsonl.zst` 压缩日志，请安装 `zstd`（例如 `brew install zstd`）。普通 JSONL 日志无需解压工具。**CC Switch 可选**，缺少匹配的计时记录时，生成速度和首事件等待会显示为 `—`。

## 查看用量

- **菜单栏**显示最新的周额度剩余百分比。主面板每分钟检查一次本地记录。没有新请求时，额度读数可能保持不变。
- **主面板**可以回看最长 30 天的周额度曲线。历史对照按模型、推理强度、输入规模和轮内阶段分组，方便区分任务构成和用量的变化。用量变化本身不能证明回答质量下降。
- **桌面小组件**支持小、中、大三种尺寸。打开应用后，在桌面右键选择「编辑小组件」，搜索 Codex Pulse。默认构建使用临时签名，macOS 可能不加载扩展。详见[本机签名和组件检查](CodexPulse/README.md#本机签名和组件检查)。

<p align="center">
  <img src="docs/widget.png" width="334" alt="中号桌面小组件，显示周剩余额度、TPS、缓存命中率和推理占比">
</p>

两张预览均由应用使用模拟数据渲染，`gpt-demo` 仅用于演示。

## 数据与隐私

应用读取 `~/.codex/sessions` 和 `~/.codex/archived_sessions` 下的会话日志，按需只读查询 `~/.cc-switch/cc-switch.db`。增量索引和组件快照保存在本机，不保存对话正文。日志格式和可用字段会影响统计结果。多个账号共用日志目录时，周额度记录可能混合。

更多细节见[使用说明与统计口径](CodexPulse/README.md)。反馈问题时请使用脱敏示例，避免附上真实会话、数据库、密钥或完整的 `.pulse` 目录。

## 验证构建

在包含 `build.sh` 的目录中运行以下命令。第一条只使用模拟记录。第二条需要已构建的应用，检查签名、版本和 WidgetKit 启动入口。

```sh
/usr/bin/python3 -B test_monitor.py
/usr/bin/python3 -B check_widget.py "Codex Pulse.app"
```

## 许可证

[MIT](LICENSE) © 2026 guruikangalex
