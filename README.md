# QuotaIsland · 额度岛

**An offline AI quota monitor for the MacBook notch.** See remaining Codex quota, check Claude Desktop usage when available, and track three Antigravity profiles manually. SwiftUI + AppKit, Apple Silicon, macOS 14+. The interface is in Simplified Chinese.

**把 AI 剩余额度、记录时间和下次重置放到 MacBook 刘海旁。** 鼠标移入展开，点击图钉固定。无需登录额度岛，无广告、遥测或联网查询。

[Download / 下载](https://github.com/zhangzhengcheng94-pixel/QuotaIsland/releases/latest) · [中文说明](#中文说明) · [Report an issue / 报告问题](https://github.com/zhangzhengcheng94-pixel/QuotaIsland/issues/new/choose)

<img src="docs/preview.png" width="552" alt="QuotaIsland showing simulated five-hour and weekly quotas, manual entries and reset countdowns">

*Synthetic example · 演示数字均为虚构，预览使用本地模拟数据。*

## What the numbers mean

| Provider | Source | Reset time |
|---|---|---|
| Codex | Local session events, 5-hour and/or weekly | From the same event |
| Claude Desktop | Latest local usage sample under one hour old, or manual entry | Unknown unless entered manually |
| Antigravity | Manual entry for the main profile and two clones | Optional local date and time per window |

The compact view uses the lowest remaining percentage across valid windows for each row. In used mode it shows the corresponding highest usage. Percentages from separate pools are never added. A clock flags old readings after 15 minutes. Expired percentages disappear until a new reading arrives. A dash indicates missing data. A refresh only checks files. It cannot force a provider update.

## Build and run

Install Apple's Command Line Tools. Build locally with no package downloads. Use an empty output directory for a new build.

```sh
git clone https://github.com/zhangzhengcheng94-pixel/QuotaIsland.git
cd QuotaIsland
bash test.sh
bash build.sh build
codesign --verify --deep --strict build/QuotaIsland.app
open build/QuotaIsland.app
```

Release builds are ad hoc signed and **not notarized**. macOS may block the downloaded app. You can build from source instead. No administrator access or Accessibility permission is required. Use the menu at the top right to quit or change polling frequency.

## Privacy and accuracy

The app checks the macOS sandbox and network restrictions before reading local data. It fails closed on an unsupported sandbox check. See [Gate.c](Gate.c), [entitlements](Local.entitlements) and [readers](Sources/Services.swift). Optional `bash verify-local.sh` checks local source availability inside a signed sandbox. The ordinary test suite uses synthetic fixtures.

- Codex files also contain conversations. The reader examines bounded tails in memory under `~/.codex/sessions`, filters for usage events, and retains parsed quota fields in memory. No transcript export. It checks files modified in the past eight days, including resumed older sessions, usually reading 512 KiB and falling back to 4 MiB if needed. It may miss older events or unsupported formats. Multiple accounts sharing the same directory cannot be distinguished.
- Claude Desktop may omit percentages from `~/Library/Application Support/Claude/plan-usage-history.json`. The app never infers a paid plan from missing data.
- Manual entries live in memory until cleared or quit. UI preferences persist locally. The public build has no Gemini account binding or profile access. Other apps and system backups have their own privacy settings.

## 中文说明

在终端按上面的命令构建，或在 Releases 下载 Apple 芯片版。下载版仅有本地签名，未做 Apple 公证，如系统拦截可自行从源码构建。

1. 鼠标移到屏幕顶部展开，切换「剩余」或「已用」。小钟表示记录已超过 15 分钟。仅提供周额度时，5 小时栏会注明原因。
2. 点右上角菜单，选择每 1、2、5、10 或 15 分钟检查一次。底栏是下次检查本机的时间。各进度条旁边才是该额度的重置时间，可切换为倒计时。
3. 点击 Claude 或反重力各行，填写剩余百分比，可勾选「重置」填写本地时间。手动值优先，点击「清除手填」恢复读取。没有提供重置时间时显示未知。已过期的数值不会自动变成 100%。
4. 反重力主程序、分身 1 和分身 2 分开记录。若共用账号，请勿将百分比相加。公开版不绑定个人 Gemini 账户。
5. 本地日志可能延迟、缺失或改变格式。需要核实时，请以客户端额度页面为准。公开反馈请提供虚构样例，切勿粘贴会话、账号、完整日志或密钥。

## Contribute

Reproduce parsing bugs with invented inputs in [Tests/Checks.swift](Tests/Checks.swift). Include the macOS and client versions and expected behavior. Please keep all data sources offline.

[MIT license](LICENSE). Inspired by CodexIsland. [Upstream notice](Resources/CodexIsland-LICENSE.txt). Independent project, unaffiliated with the service providers.
