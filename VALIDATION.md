# MOD-70 验证记录

环境：macOS 27.0.1、Xcode 27.1、Swift 6.4，iPhone 17 Pro Simulator／iOS 26.5／arm64。工程最低部署版本 iOS 17；本机没有 iOS 17 runtime，未在 iOS 17 或实体 iPhone 上执行。

## 自动验证

```sh
swift test --package-path Core
xcodebuild -project Moshu.xcodeproj -scheme Moshu -configuration Debug \
  -destination 'id=<iPhone simulator UDID>' -derivedDataPath DerivedData \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES test
./scripts/build.sh
```

- Core：17 项，覆盖全部 43 本／160693 词、SM-2、题型与卡片评分、跨书前缀、原子保存失败、五文件迁移和微秒日期、导入前备份、schema 与 pending clear、导出无密钥、模拟网络协议与取消、供应商错误不泄露响应或密钥。
- App：6 项，覆盖 25 题补队列、错题换型重试、返回卡片不重复写进度、保存失败不前进、备份后原子清理并保留配置、损坏隔离、唯一端点的假钥匙串读写。
- UI：4 项，覆盖五个底部入口与保留学习队列、答错详情、卡片前后移动、偏好开关与切书、模拟生成阅读／译文／目标词详情／理解题／历史，以及听音题与忽略大小写和空白的拼写。

UI 测试通过 Debug 专用启动参数注入独立临时目录与 URLProtocol 假响应；Release 不包含这些夹具。每次测试结束终止 App。没有真实 AI 请求、真实 Key 或用户进度参与测试。

## 验证边界

Simulator Release 包是可运行预览，不是 App Store／TestFlight 分发包。真机证书、iOS 17 实际运行、真人听音质量和无障碍实机操作仍需验收；供应商真实连接和计费接口未调用。用户已有旧沙盒的取出步骤取决于旧版分发方式；五个导入文件的兼容与保真已在临时夹具上验证。

独立验收清单仍由验收任务确认，本实现任务交付后进入 in_review，不把父任务标为完成。
