# MOD-70 验证记录

环境：macOS 27.0.1、Xcode 27.1、Swift 6.4。实际设备为 iPhone 18 Pro Simulator／iOS 27.0／arm64，UDID `CE06378C-DC9D-4468-A4A2-EB24F2D0ECCD`。工程最低部署版本 iOS 17。

Xcode 的 iPhone 18 Pro 设备类型要求运行时至少 iOS 27.0。使用已安装 iOS 26.5 创建该设备被 CoreSimulator 以 Incompatible device／SimError 403 拒绝；本机 iOS 27.1 镜像又仅允许其指定设备类型。最终安装兼容的 iOS 27.0，创建并启动真正的 iPhone 18 Pro，未把 iPhone 17 Pro 改名替代。旧 iPhone 17 Pro 已停止。

## 自动与交互验证

使用 Codex Build iOS Apps 插件配置的 XcodeBuildMCP 后端完成 build、install、launch、test、语义界面观察、点击、触控及截图。当前工具入口以该后端 CLI 执行，结果包含明确的 `didError: false` 和 Simulator UDID。

- Core：17 项通过。覆盖 43 本／160693 词、SM-2、题型与竖滑评分、跨书前缀、原子保存失败、五文件迁移与微秒日期、备份、schema/pending clear、无密钥备份、模拟网络与取消、供应商错误不泄露响应或密钥。验证模型使用 POST chat/messages 请求，不以模型目录可访问冒充所选模型可用。
- App：8 项通过。覆盖 25 题补队列、错题换型重试、回看不重复写进度、保存失败不前进、备份后清理与保留配置、损坏隔离、唯一端点的假钥匙串读写、一次自动迁移后清理不复活旧数据、跨书阅读候选与保留到期词的换批。
- UI：5 项通过。五个底栏与队列保留；答错详情、收藏和移除确认、详情中切换模式；跟手卡片翻页/回看、两个偏好开关和切书；模拟生成、书成、开始阅读、点词释义、生词表、翻译、理解题、返回历史；听音与拼写；未配置 AI 的原版空状态、服务商选择、字段校验、展开 Base URL 和放弃未保存修改。
- 最终完整 Simulator 测试：13 通过、0 失败、0 跳过（8 App + 5 UI），无编译警告或错误。
- Release：插件构建、安装和启动成功，无编译警告或错误。最终五页截图来自该 Release App；与同机运行的原 Flutter 页面逐页比较，见 `REPLICA.md` 与 issue 的并排图附件。

UI 测试通过 Debug 专用启动参数注入独立临时目录与 URLProtocol 假响应。Release 不含测试夹具。没有真实 AI 请求、真实 Key 或用户进度参与测试；不会产生模型费用。发音使用有道词音缓存，失败自动回退系统朗读。

## 复现

```sh
swift test --package-path Core
xcodebuild -project Moshu.xcodeproj -scheme Moshu -configuration Debug \
  -destination 'id=<iPhone simulator UDID>' -derivedDataPath DerivedData \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES -parallel-testing-enabled NO test
MOSHU_SIMULATOR_UDID=<iPhone simulator UDID> ./scripts/build.sh
```

实际执行的插件 JSON 结果、xcresult 测试摘要、交互截图与运行时兼容记录随 issue 的验证附件提供。Flutter 基准为原仓库 `03ec93a6`；原 Android、Web、Flutter 工程保持干净。

## 验证边界

iPhone 18 Pro 搭配 iOS 26.5 在本机设备类型定义中不成立，不能声称在该组合验收。本机未安装 iOS 17 runtime，因此最低版本的实际运行尚未验证；Release 二进制最低部署版本为 17.0。

已安装的是 Simulator App，不是实体 iPhone 分发包。本插件在这台机器上未提供可用的开发者 Team、设备描述文件及真机签名，因此没有生成 TestFlight/App Store 或真机安装包。真实模型服务、真人音质及 VoiceOver 实机体验未调用或验证。界面没有增加要求用户自行安装、拖入 App 或代替代理走查的步骤。
