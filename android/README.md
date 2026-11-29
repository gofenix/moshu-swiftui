# 墨书 Android

原生 Kotlin / Jetpack Compose 手机端。界面和交互以仓库内的 SwiftUI 版与 [Kami 视觉规范](../DESIGN.md) 为基准。

## 构建

需要 JDK 17、Android SDK Platform 36 和 Build Tools 35.0.0。支持 Android 8.0（API 26）及以上。可在 Android Studio 打开本目录，也可从本目录运行：

    ./gradlew :app:assembleDebug :app:testDebugUnitTest

APK 生成在 app/build/outputs/apk/debug/app-debug.apk。调试包的应用 ID 为 com.codeword.moshu.android。

## 数据和资源

- 构建直接从 SwiftUI 版使用的资源目录打包词库、离线例句、字体与应用图标，以及对应的来源和许可。
- 学习进度和阅读历史保存在应用沙盒内。清理学习数据前创建备份。AI 地址和模型是普通配置，API Key 由 Android Keystore 保护并按服务地址隔离。
- AI 阅读支持 OpenAI / Anthropic 兼容服务。远程服务要求 HTTPS，HTTP 仅限 Android 设备本身的回环地址。系统朗读使用设备安装的英语语音。
