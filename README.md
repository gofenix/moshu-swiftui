# 墨书

本仓库包含各自独立构建的 SwiftUI iPhone 版与原生 Android 版。Android 使用 Kotlin / Jetpack Compose，沿用当前 iPhone 版的 Kami 视觉、词库和学习流程。构建方式见 [Android 工程](android/README.md)。

## SwiftUI iPhone 版

完整复刻现有墨书移动端的 Swift/SwiftUI 实现，最低 iOS 27（跟随当前 Xcode 27.1 发布基线，不再维护旧系统分支）。底部五个入口：单词、阅读、图表、词书、设置。保留 SM-2、本地学习进度、43 本词书、发音和用户自备 AI 阅读服务。没有 Flutter、WebView 或 Dart 运行时。

这是与旧 codeword 仓库分开的独立 iOS 工程。原有 Android、Web 和 Flutter 发布流程不作改动。不包含 macOS 窗口、菜单栏或应用内安装更新。

打开 `Moshu.xcodeproj`，选择 `Moshu` scheme 与 iPhone 模拟器运行。真机运行需要用户自己的开发签名。本地 Swift 包 `Core` 包含业务与词库，无远程 Swift 包依赖。

## 构建与启动

需要 macOS、Xcode 和已安装的 iPhone Simulator runtime，Swift 6.2 或更新工具链。首次使用先打开 Xcode 完成系统组件安装。

```sh
./scripts/build.sh
./scripts/run.sh
```

脚本选择当前已启动的 iPhone 模拟器，否则启动可用列表中的第一台 iPhone。可以设置 `MOSHU_SIMULATOR_UDID` 指定设备。Release 构建产物为 `dist/Moshu-iPhone-Simulator.zip`。本任务已由代理在 iPhone 18 Pro 模拟器完成构建、安装和交互验证。复现安装可执行：

```sh
./scripts/run.sh /path/to/Moshu.app
```

该附件用于 Apple Silicon Mac 上的 iPhone 模拟器，不能安装到实体 iPhone。真机请打开工程，在 Signing & Capabilities 选择自己的 Team，并使用自己的 Bundle Identifier；工程没有预置开发者证书。

```sh
./scripts/test.sh
```

测试仅使用临时数据与模拟网络，不调用真实 AI 服务。重新生成 Xcode 工程可运行 `python3 scripts/generate-project.py`，无需安装生成器。

## 已实现的主流程

- 单词：到期优先队列、SM-2、四类测验、错题换型重试、竖滑卡片、收藏和移出、词音缓存与系统朗读。
- 阅读：已学词选择、BYOK、OpenAI／Anthropic 兼容协议、译文与理解题、目标词详情、离线历史。
- 图表：今日进度、掌握分布、14 天趋势、90 天热力图、学习节奏。
- 词书：43 本随包词书、搜索筛选、切书即学；保留原始 wordId 和旧版复习归属规则。
- 设置：学习偏好、用户自备 AI、安全密钥存储、原版分组、单独 AI 配置页和学习数据清理。

当前界面采用 Kami 启发的暖米纸、油墨蓝与衬线排版，规范见 [DESIGN.md](DESIGN.md)。五个入口和原有学习、阅读流程保留。与旧版的功能对应见 [REPLICA.md](REPLICA.md)。

原生数据是原子提交的单个 JSON。迁移方式和旧格式行为见 [MIGRATION.md](MIGRATION.md)，验证范围与未覆盖环境见 [VALIDATION.md](VALIDATION.md)。

AI 地址与模型保存在普通配置，API Key 仅存在本 App 的系统钥匙串，按服务地址隔离。Key 不进入导出、词库、日志或源码；设置页面只从钥匙串属性读取掩码。旧 App 的钥匙串不自动读取，换容器后需要重新填写。远端 AI 只允许 HTTPS，本机 Ollama 允许 loopback HTTP。仅点击生成或“验证并保存”时请求 AI；发音会请求有道词音并缓存在本地，失败自动回退 iOS 系统朗读。

词库来源为 [Qwerty Learner](https://github.com/RealKai42/qwerty-learner) 与 [墨书](https://github.com/gofenix/codeword) 当前的合并版数据，保留 wordId 和目录顺序；许可与来源见 `Core/Sources/MoshuCore/Resources`。原生实现按 GPL-3.0-or-later 提供。
