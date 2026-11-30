# Project Eye

一个基于 `20-20-20` 规则的用眼休息提醒软件（Windows / macOS），帮助你保持健康的工作状态，追踪每天的用眼情况。

[![Build installers](https://github.com/Indigo6/ProjectEye/actions/workflows/build-installers.yml/badge.svg)](https://github.com/Indigo6/ProjectEye/actions/workflows/build-installers.yml)
[![Latest release](https://img.shields.io/github/v/release/Indigo6/ProjectEye?display_name=tag)](https://github.com/Indigo6/ProjectEye/releases/latest)

你可以设定好提醒间隔时间（默认20分钟）和休息时间（默认20秒），当程序启动后开始计时，每到达一次提醒间隔时间，就会弹出一个覆盖全屏幕的窗口提示该休息了。默认情况下你可以选择 `跳过` 或 `开始休息` ，选择 `跳过` 窗口将关闭并重新开始计时，选择 `开始休息` 程序会以从设定的休息时间（秒）开始倒计时，此时你应该将视线离开屏幕眺望远方至少6米远处放松双眼，当倒计时结束程序会播放提示音通知你。

<p align="center">
  <img alt="tipwindow" src="https://raw.githubusercontent.com/Planshit/ProjectEye/master/screenshot/tipwindow.jpg">
</p>

## 什么是20-20-20规则

即每 **20** 分钟，将注意力集中在至少 **20** 英尺（ **6** 米）远的地方 **20** 秒。遵循这个规则可以有效地缓解你的用眼疲劳，保护视力健康。

[参考资料：https://opto.ca/health-library/the-20-20-20-rule](https://opto.ca/health-library/the-20-20-20-rule)

## 亮点

- 全屏状态（全屏游戏、全屏看视频）免打扰功能；
- 进程跳过白名单设置功能，在运行白名单中的程序时不弹出提醒；
- 多个扩展显示器支持；
- 数据统计，用眼时长、休息时长、跳过次数；
- 离开监听，当检测到用户离开电脑时停止计时直到回来；
- 所见即所得地自定义（设计）全屏提示窗口；
- 番茄时钟功能；

*部分功能需要自行在选项中开启才生效。*

Windows 客户端基于 .NET Framework / WPF；macOS 客户端是独立的原生 AppKit 菜单栏应用。两端覆盖核心提醒、番茄时钟、统计与常用设置，但界面和个别高级功能并非完全一致。

## 下载安装

请从本仓库的 [Releases](https://github.com/Indigo6/ProjectEye/releases) 下载对应平台的最新版本：

- `ProjectEye-windows-x64.zip`：Windows x86_64 便携包，解压后运行 `ProjectEye.exe`；
- `ProjectEye-macos-arm64.dmg`：macOS Apple Silicon（M 系列芯片）磁盘映像。

每次 push 或 pull request 都会在 [GitHub Actions](https://github.com/Indigo6/ProjectEye/actions/workflows/build-installers.yml) 中生成临时构建产物；推送 `v*` 标签（例如 `v1.5.0`）后，构建成功的 Windows 与 macOS 包会自动上传到同名 GitHub Release，无需手动下载再上传。

休息时长会随自上次确认休息以来的累计工作时长增长：每工作 30 分钟对应休息 90 秒（例如 45 分钟对应 135 秒、60 分钟对应 180 秒），不足一秒向上取整，且不低于设置中的最低休息时长。跳过、延后和重启保留累计工作时间，完成休息或选择“我刚休息过”后清零；未确认时长不参与计算。此规则用于普通护眼提醒，番茄钟仍使用单独设置的休息时长。

macOS 版本是原生菜单栏应用，支持：

- 工作/休息倒计时、多显示器全屏提醒、预提醒与超时行为；
- 全屏应用和进程白名单免打扰、离开检测、定时暂停；
- 每日用眼/休息/跳过/番茄统计、CSV 导出和简易视力测试；
- 四轮番茄时钟、交互通知、声音及全局快捷键；
- 主题、自动深色模式、提醒文案/颜色/透明度/字号设计和实时预览；
- 登录启动、通知、设置持久化及 GitHub Release 更新检查。

macOS 构建在配置 Apple 凭据后会自动使用 Developer ID 签名、提交 Apple 公证，并为应用和 DMG 附加公证票据。未配置凭据时仍生成临时签名包，Actions 摘要会明确标注；首次打开被拦截时，在“系统设置 → 隐私与安全性 → 仍要打开”中放行可信构建。

仓库 Actions Secrets 的签名配置：

- `MACOS_CERTIFICATE_P12_BASE64`：Developer ID Application 证书及私钥导出的 `.p12` 的 Base64；
- `MACOS_CERTIFICATE_PASSWORD`：`.p12` 导出密码；
- `MACOS_SIGNING_IDENTITY`：完整的 `Developer ID Application: 姓名 (TEAMID)`；
- `APPLE_ID`、`APPLE_TEAM_ID`、`APPLE_APP_SPECIFIC_PASSWORD`：Apple 账号、团队 ID 与 App 专用密码。

全部不配置时使用临时签名；只配置一部分或签名/公证失败时，构建失败，避免误发为已公证包。

全局快捷键若被系统拦截，需要在“系统设置 → 隐私与安全性 → 输入监控”中授权。如果系统提示应用仍在运行，可先在“活动监视器”中退出 ProjectEye，或执行 `pkill -x ProjectEye`，再替换 `/Applications/Project Eye.app`。

成功启动后你将在右下角的状态栏中看到 😎 图标，右键显示菜单，双击启动或关闭番茄时钟模式。

## 运行环境

OS: Windows 7/10/11（x86_64）；macOS 12+（Apple Silicon）

Windows Runtime: [.NET Framework 4.5+](https://dotnet.microsoft.com/download/dotnet-framework)

## 其他

[帮助文档](https://littlepanda.gitbook.io/project-eye/)
