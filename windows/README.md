# QuotaIsland Offline for Windows · Preview

Portable, unsigned Win32 app for Windows 10/11. Download **x64** for most Intel and AMD PCs or **ARM64** for Windows on Arm. Extract the ZIP and run QuotaIsland-Offline.exe. The native UI has been cross-compiled, not tested on a physical Windows desktop. Check the SHA-256 before launching. If Windows blocks the unsigned binary, build from source or wait for a signed build.

- Hover at the top center to expand. Click Pin to keep it open. The minus sign collapses it and × quits. The compact view shows Codex (CX), Claude (CL), Antigravity main (A), Clone 1 and Clone 2.
- Click 中文 or English to switch languages. Click Remaining or Used to switch percentages and the column headings to switch between local resets and countdowns.
- The app rechecks files every two minutes. Refresh checks immediately. * marks a manual entry and ~ marks a sample over 15 minutes old.
- Select a Claude or Antigravity cell, enter **remaining** percent, then optionally a local reset as YYYY-MM-DD HH:MM. Tab switches fields. Enter saves, Esc cancels, Clear removes that override. Manual values and settings are session-only.

**More AI** switches to eight extra session-only trackers. Click a Quota A or B cell to enter a remaining percentage or a ratio such as 12/20. Pick an optional future local reset using YYYY-MM-DD HH:MM. These slots have independent reset dates. Clear removes the selected slot. The compact labels are GK (Grok), GP (ChatGPT), CP (GitHub Copilot), CU (Cursor), PX (Perplexity), DS (DeepSeek), KM (Kimi) and QW (Qwen). Switch back with Main.

## Data boundary

No HTTP client, login, telemetry, remote fonts, server, or background updater. The Windows build is a normal desktop process without the macOS sandbox. It checks fixed local drives and skips reparse points and offline files. Codex session tails can include conversation bytes. Parsing is in memory. No quota log is saved.

- %USERPROFILE%\.codex\sessions — up to the last 4 MiB per candidate rollout file modified in the past 8 days. The newest supported event supplies the percentages. No WSL, custom CODEX_HOME or account switching detection.
- %APPDATA%\Claude\plan-usage-history.json — optional local history, at most 512 KiB. Availability depends on the Claude build and installation type. Unsupported layouts and absent data show an empty cell. Antigravity is manual only.

## Build from source

With Go 1.24+ installed, run these commands inside windows in PowerShell. No external modules are required.

```powershell
go test ./...
go vet ./...
go build -trimpath -buildvcs=false -ldflags="-s -w -H=windowsgui" -o QuotaIsland-Offline.exe .
```

To cross-compile both Windows targets on macOS or Linux, run `sh windows/build.sh` from the repository root. Distribute GO-LICENSE.txt and the project LICENSE with the executable.

## Windows 中文说明

Windows 10/11 免安装预览版，普通英特尔和 AMD 电脑选 x64，Windows ARM 设备选 ARM64。请先解压，运行 QuotaIsland-Offline.exe。此版尚未在 Windows 真机验证，也没有数字签名。若系统拦截，可按上面的命令自行编译。

移到屏幕顶部中央展开。点击「固定」常驻，减号收起，× 退出。点击「剩余」切换已用，点击周期标题切换重置时间或倒计时。右上角可切换中英文。本机每两分钟检查一次。

点击 Claude 或反重力的额度格，输入剩余百分比，可选填本地重置时间，格式为 YYYY-MM-DD HH:MM。回车保存，Esc 取消。「清除」撤销手填。* 表示手填，~ 表示超过 15 分钟。手填值和设置退出后清除。

「更多 AI」支持 Grok、ChatGPT、GitHub Copilot、Cursor、Perplexity、DeepSeek、Kimi、通义千问。点击额度 A 或额度 B 输入剩余百分比或剩余量/总量（如 12/20）。可选填未来重置时间，两栏互相独立，未预设周期。点击「主面板」返回。新增八项全部为手填，退出后清空。

Windows 版未使用 macOS 沙盒。程序不主动联网，仅读取上述本机路径。若客户端未写入额度，或使用了不同目录，就可能无法自动获取。不支持 WSL 路径。请勿将真实日志或账号发到公开反馈区。
