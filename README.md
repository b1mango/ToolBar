# ToolBar

<p align="center">
  <img src="Resources/AppIcon.png" alt="ToolBar" width="112" height="112" />
</p>

<p align="center">macOS 原生菜单栏工具箱，支持 UU 远控限速、网络诊断与资源监控</p>

<p align="center">
  <a href="https://github.com/b1mango/ToolBar/releases/tag/v0.0.1"><img src="https://img.shields.io/badge/release-0.0.1-2ea043" alt="release 0.0.1" /></a>
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-1f6feb" alt="macOS 14+" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-f5c542" alt="MIT" /></a>
</p>

<p align="center">中文 · <a href="README.en.md">English</a></p>

## 功能

- 在菜单栏查看 CPU、内存、网络和磁盘的实时变化，点击指标查看进程排行
- 识别 UU 远控会话，自动限制其他应用的下载速度，单独放行 UU 连接
- 检测网络延迟、抖动和未回复率，检查 DNS 解析结果与出口 IP
- 对比直连、代理和局域网的上传与下载速度
- 按应用或域名查看 Clash 实际出口、策略链和命中规则
- 按端口或 PID 查找本机 TCP 监听、UDP 端口及对应进程路径
- 定时或持续保持 Mac 唤醒，可选屏幕常亮
- 预览并调整菜单栏图标间距，支持恢复系统默认值
- 生成 T3 夜间托管指令，查看任务进度与晨报，按需停止派发新任务

## 界面

![远控优先 · UU 连接单独放行，其他应用共享下行限额](docs/screenshots/remote.webp)

| 代理查询 | 菜单栏管理 |
| :---: | :---: |
| ![按应用查看代理线路与命中规则](docs/screenshots/proxy.webp) | ![对比系统默认间距和当前间距](docs/screenshots/spacing.webp) |

截图中的网络数据为示例。

## 安装

[下载 macOS 安装包](https://github.com/b1mango/ToolBar/releases/download/v0.0.1/ToolBar-0.0.1-mac-arm64.dmg) · [变更记录](CHANGELOG.md)

适用于搭载 Apple 芯片的 Mac，需 macOS 14 或更高版本。打开 DMG，将 **ToolBar** 拖入「应用程序」，再从那里启动。

应用采用本机临时签名，未经 Apple 公证。若 macOS 阻止首次打开，请先确认下载来源，再到「系统设置 → 隐私与安全性」查看打开选项。

单击菜单栏的 **T** 图标查看资源，右击打开主窗口，按 `⌘K` 搜索工具。首次使用「远控优先」时，点「授权限速」完成管理员验证。远控期间，其他应用默认共享 **2 MB/s** 的下行带宽。

## 开发

使用 SwiftUI、AppKit 和 Swift Package Manager。构建需要 Xcode Command Line Tools 和 Swift 5.10 或更高版本。

```sh
git clone https://github.com/b1mango/ToolBar.git
cd ToolBar
swift run ToolBarChecks
./Scripts/build.sh
open dist/ToolBar.app
```

构建产物位于 `dist/`。可选工具配置、系统服务管理和代码结构见[使用与开发指南](docs/Guide.md)。

## License

[MIT](LICENSE)
