# 墨书 · SwiftUI iPhone 版

完整复刻现有墨书移动端的 Swift/SwiftUI 实现，最低 iOS 17。底部五个入口：单词、阅读、图表、词书、设置。保留 SM-2、本地学习进度、43 本词书、发音和用户自备 AI 阅读服务。没有 Flutter、WebView 或 Dart 运行时。

这是与旧 codeword 仓库分开的独立 iOS 工程。原有 Android、Web 和 Flutter 发布流程不作改动。不包含 macOS 窗口、菜单栏或应用内安装更新。

打开 `Moshu.xcodeproj`，选择 `Moshu` scheme 与 iPhone 模拟器运行。真机运行需要用户自己的开发签名。本地 Swift 包 `Core` 包含业务与词库，无远程 Swift 包依赖。

词库来源为 [Qwerty Learner](https://github.com/RealKai42/qwerty-learner) 与 [墨书](https://github.com/gofenix/codeword) 当前的合并版数据，保留 wordId 和目录顺序；许可与来源见 `Core/Sources/MoshuCore/Resources`。原生实现按 GPL-3.0-or-later 提供。
