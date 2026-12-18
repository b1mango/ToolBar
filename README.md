# ToolBar

<p align="center">
  <img src="Resources/AppIcon.png" alt="ToolBar" width="112" height="112" />
</p>

<p align="center">macOS 原生菜单栏工具箱，支持 UU 远控限速、网络诊断与资源监控</p>

<p align="center">
  <a href="Resources/Info.plist"><img src="https://img.shields.io/badge/version-1.4.0-2ea043" alt="version 1.4.0" /></a>
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B-1f6feb" alt="macOS 14+" />
  <a href="Package.swift"><img src="https://img.shields.io/badge/Swift-5.10%2B-f5c542" alt="Swift 5.10+" /></a>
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

截图来自 ToolBar 测试版，网络数据为示例。

## 安装

需要 macOS 14 及以上版本、Xcode Command Line Tools 和 Swift 5.10 或更高版本。[下载源码](https://github.com/b1mango/ToolBar/archive/refs/heads/main.zip)并解压，在项目目录运行以下命令。

```sh
./Scripts/build.sh
open dist/ToolBar.app
```

单击菜单栏的 **T** 图标查看资源，右击打开主窗口，按 `⌘K` 搜索工具。首次使用「远控优先」时，点「授权限速」完成管理员验证。远控期间，其他应用默认共享 **2 MB/s** 的下行带宽。

## 开发

使用 SwiftUI、AppKit 和 Swift Package Manager，无第三方 Swift 包依赖。

```sh
git clone https://github.com/b1mango/ToolBar.git
cd ToolBar
swift build
swift run ToolBarChecks
./Scripts/build-test.sh
```

桌面测试版可与正式版并行运行。测试版仅预览限速效果，菜单栏间距调整会实际生效。可选工具配置、系统服务管理和代码结构见[使用与开发指南](docs/Guide.md)。

## License

本仓库暂未指定许可证。
