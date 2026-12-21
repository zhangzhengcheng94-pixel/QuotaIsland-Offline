# QuotaIsland Offline · 额度岛

**AI quota monitor for Windows and macOS.** Hover at the top of your screen to see Codex and Claude usage, track Antigravity profiles manually, and watch reset countdowns. English and 简体中文. No sign-in, ads, or telemetry.

**离线 AI 额度灵动岛** · 自动读取可用的 Codex 和 Claude 本机记录，支持反重力主程序及两个分身手填。中英文可切换。

| Platform · 系统 | Download · 下载 v1.4.0 |
|---|---|
| Windows 10/11 · Intel & AMD | [Windows x64 · Preview](https://github.com/zhangzhengcheng94-pixel/QuotaIsland-Offline/releases/download/v1.4.0/QuotaIsland-Offline-1.4.0-Windows-x64.zip) |
| Windows on Arm | [Windows ARM64 · Preview](https://github.com/zhangzhengcheng94-pixel/QuotaIsland-Offline/releases/download/v1.4.0/QuotaIsland-Offline-1.4.0-Windows-arm64.zip) |
| macOS 14+ · Apple Silicon | [Mac ARM64](https://github.com/zhangzhengcheng94-pixel/QuotaIsland-Offline/releases/download/v1.4.0/QuotaIsland-Offline-1.4.0-macOS-arm64.zip) |

Windows builds are unsigned and cross-compiled. Real Windows desktop validation is pending. [Windows guide · Windows 使用说明](windows/README.md) · [Checksums](https://github.com/zhangzhengcheng94-pixel/QuotaIsland-Offline/releases/download/v1.4.0/SHA256SUMS.txt) · [反馈 / Feedback](https://github.com/zhangzhengcheng94-pixel/QuotaIsland-Offline/issues/new/choose)

<img src="docs/demo.gif" width="640" alt="MacBook notch expanding into the offline quota dashboard, counting down and collapsing">

*macOS demo with synthetic values. [中文动态演示](docs/demo-zh.gif) · 使用虚构额度，Windows 界面略有不同。*

## What the numbers mean

| Provider | Source | Reset time |
|---|---|---|
| Codex | Local session events, 5-hour and/or weekly | From the same event |
| Claude Desktop | Latest local usage sample under one hour old, or manual entry | Unknown unless entered manually |
| Antigravity | Manual entry for the main profile and two clones | Optional local date and time per window |

The compact view uses the lowest remaining percentage across valid windows for each row. In used mode it shows the corresponding highest usage. Percentages from separate pools are never added. A clock on Mac or ~ on Windows flags old readings after 15 minutes. Expired percentages disappear until a new reading arrives. A dash indicates missing data. A refresh only checks files. It cannot force a provider update.

## macOS · Build and run

Install Apple's Command Line Tools. Build locally with no package downloads. Use an empty output directory for a new build.

```sh
git clone https://github.com/zhangzhengcheng94-pixel/QuotaIsland-Offline.git
cd QuotaIsland-Offline
bash test.sh
bash build.sh build
codesign --verify --deep --strict "build/QuotaIsland Offline.app"
open "build/QuotaIsland Offline.app"
```

Release builds are ad hoc signed and **not notarized**. macOS may block the downloaded app. You can build from source instead. No administrator access or Accessibility permission is required. Use the menu at the top right to switch between English and 简体中文, change polling frequency or quit.

## Privacy and accuracy

The Mac app checks the macOS sandbox and network restrictions before reading local data. It fails closed on an unsupported sandbox check. See [Gate.c](Gate.c), [entitlements](Local.entitlements) and [readers](Sources/Services.swift). Optional `bash verify-local.sh` checks local source availability inside a signed sandbox. The ordinary test suite uses synthetic fixtures.

- On macOS, Codex files also contain conversations. The reader examines bounded tails in memory under `~/.codex/sessions`, filters for usage events, and retains parsed quota fields in memory. No transcript export. It checks files modified in the past eight days, including resumed older sessions, usually reading 512 KiB and falling back to 4 MiB if needed. It may miss older events or unsupported formats. Multiple accounts sharing the same directory cannot be distinguished.
- Claude Desktop may omit percentages from `~/Library/Application Support/Claude/plan-usage-history.json`. The app never infers a paid plan from missing data.
- Manual entries live in memory until cleared or quit. Mac UI preferences persist locally. The public build has no Gemini account binding or profile access. Other apps and system backups have their own privacy settings.

## 中文说明

Windows 版尚未签名或完成真机测试，请先阅读 [Windows 使用说明](windows/README.md)。Mac 版可在右上角菜单切换中英文。

Mac 用户在终端按上面的命令构建，或在 Releases 下载 Apple 芯片版。下载版仅有本地签名，未做 Apple 公证，如系统拦截可自行从源码构建。

1. 鼠标移到屏幕顶部展开，切换「剩余」或「已用」。小钟表示记录已超过 15 分钟。仅提供周额度时，5 小时栏会注明原因。
2. 点右上角菜单，选择每 1、2、5、10 或 15 分钟检查一次。底栏是下次检查本机的时间。各进度条旁边才是该额度的重置时间，可切换为倒计时。
3. 点击 Claude 或反重力各行，填写剩余百分比，可勾选「重置」填写本地时间。手动值优先，点击「清除手填」恢复读取。没有提供重置时间时显示未知。已过期的数值不会自动变成 100%。
4. 反重力主程序、分身 1 和分身 2 分开记录。若共用账号，请勿将百分比相加。公开版不绑定个人 Gemini 账户。
5. 本地日志可能延迟、缺失或改变格式。需要核实时，请以客户端额度页面为准。公开反馈请提供虚构样例，切勿粘贴会话、账号、完整日志或密钥。

## Contribute

Reproduce parsing bugs with invented inputs in [Mac tests](Tests/Checks.swift) or [Windows tests](windows/quota_test.go). Include the macOS and client versions and expected behavior. Please keep all data sources offline.

[MIT license](LICENSE). Inspired by CodexIsland. [Upstream notice](Resources/CodexIsland-LICENSE.txt). Independent project, unaffiliated with the service providers.
