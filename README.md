# 工具合集 · ToolBar

ToolBar 是一款原生 macOS 菜单栏工具箱。点开菜单栏就能查看 Mac 的资源占用，使用 UU 远控时还能自动限制其他应用的下载速度，为远控画面留出带宽。

## 功能介绍

| 工具 | 功能 |
| --- | --- |
| 资源监控 | 查看 CPU、内存、网络和磁盘的实时趋势及进程排行 |
| 远控优先 | 识别 UU 会话，动态调整其他应用共享的下行上限，单独放行 UU 连接 |
| 网络诊断 | 检测延迟、抖动、未回复率、DNS 解析和出口 IP |
| 代理查询 | 按应用或域名查看 Clash 实际出口、策略链和命中规则 |
| 网络测速 | 测量直连、代理和局域网的上下行速度 |
| 端口管理 | 查询 TCP 监听和 UDP 端口对应的进程、PID 和路径 |
| 防休眠 | 定时或持续保持 Mac 唤醒，可选屏幕常亮 |
| 菜单栏管理 | 预览和调整菜单栏图标间距，支持恢复系统默认值 |
| 夜间托管 | 生成 T3 托管指令，查看任务进度与晨报，停止新任务派发 |

## 安装使用

支持 macOS 14 及以上版本。请先安装 Xcode Command Line Tools，确保 Swift 版本为 5.10 或更高。

在终端运行以下命令。如果已[下载源码](https://github.com/b1mango/ToolBar/archive/refs/heads/main.zip)，解压并进入项目目录后，从第三行开始执行。

```sh
git clone https://github.com/b1mango/ToolBar.git
cd ToolBar
./Scripts/build.sh
open dist/ToolBar.app
```

单击菜单栏的 **T** 图标查看资源，右击打开主窗口。按 `⌘K` 搜索工具。关闭窗口后，ToolBar 继续在菜单栏运行。

首次使用「远控优先」时，点「授权限速」并按 macOS 提示完成管理员验证。智能模式下，远控期间其他应用默认共享 **2 MB/s** 的下行带宽，下载器无需设置代理。

代理查询适配 Clash Verge，局域网测速使用 iPerf3，夜间托管对接 T3 和 Overnight Autopilot。具体配置与服务移除步骤见[使用与开发指南](docs/Guide.md)。

## 开发说明

项目使用 SwiftUI、AppKit 和 Swift Package Manager，无第三方 Swift 包依赖。

```sh
swift build                 # 编译项目
swift run ToolBarChecks     # 运行核心功能检查
./Scripts/build-test.sh     # 在桌面生成独立测试版
```

正式版构建脚本会在 `dist/` 生成本机临时签名的应用与 ZIP。测试版可与正式版并行运行，系统限速仅供预览，菜单栏间距会实际写入当前用户的全局偏好。

## 代码结构

| 目录 | 职责 |
| --- | --- |
| [Sources/ToolBar](Sources/ToolBar) | 菜单栏、窗口、工具页面与应用生命周期 |
| [Sources/ToolBarCore](Sources/ToolBarCore) | 远控识别、限速策略、网络诊断与资源采样 |
| [Sources/ToolBarShaper](Sources/ToolBarShaper) | 系统限速服务、规则更新与退出清理 |
| [Sources/NativeMetrics](Sources/NativeMetrics) | Darwin 系统接口、网络探测和本地进程通信 |
| [Tests/ToolBarCoreTests](Tests/ToolBarCoreTests) | 核心功能检查与本机集成测试 |
| [Scripts](Scripts) | 应用打包、图标生成、服务安装与验证脚本 |

## 许可证

本仓库暂未指定许可证。
