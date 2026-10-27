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

## 系统玻璃材质更新

使用 Build iOS Apps 的 `swiftui-liquid-glass` 技能与 Apple 文档审查共享 chrome。顶栏和悬浮条使用非交互 `glassEffect`；44 点圆形按钮使用系统 `.glass` 样式，120 点发音按钮使用交互玻璃；同页共存材质置于同一 `GlassEffectContainer`。五底栏和内容卡片布局保持原样。

在同一台 Moshu iPhone 18 Pro／iOS 27.0 完成插件 Release 构建、安装、五页语义观察、触控与截图，无编译警告或错误。材质前后对照来自旧 Release `e590eab` 和新版 Release，保留同一份本地进度。

另外实测深色外观，以及系统“增强对比度”触发的实色回退：设置顶栏和单词圆形按钮均保持可读与原布局。结束时恢复浅色和默认对比度，清理本任务的日志捕获进程，再以普通模式启动新版 App。前后图中的当前词书、已学、待复习和今日答题计数一致；启动次数会按原有逻辑随 App 重启增加。未在 iOS 17 runtime 实际运行。

本次 App + UI 回归覆盖 13 个场景：完整运行中其余 12 项通过；词书场景暴露整行空白区域漏点及旧测试用屏幕中央点击代替键盘提交的问题。补全原按钮点击区域，并改用键盘提交、词书标识符和可点击状态断言后，词书场景定向复测 1 通过、0 失败。没有修改业务代码或调用真实 AI。

## 验证边界

iPhone 18 Pro 搭配 iOS 26.5 在本机设备类型定义中不成立，不能声称在该组合验收。本机未安装 iOS 17 runtime，因此最低版本的实际运行尚未验证；Release 二进制最低部署版本为 17.0。

已安装的是 Simulator App，不是实体 iPhone 分发包。本插件在这台机器上未提供可用的开发者 Team、设备描述文件及真机签名，因此没有生成 TestFlight/App Store 或真机安装包。真实模型服务、真人音质及 VoiceOver 实机体验未调用或验证。界面没有增加要求用户自行安装、拖入 App 或代替代理走查的步骤。

## 2026-10-27 已对齐纸墨设计实施

本轮功能基准为 Swift `960488a`，视觉基准为 MOD-70 讨论中最后确认的单词、阅读两态、图表、词书、设置与共享 chrome 图稿。没有修改 Flutter 工程或 Core 业务代码。实现约束和资源来源见 `PAPER_STYLE.md`。

- Core 的 17 项测试通过。完整 App/UI 运行中，原有 13 项通过；新增检查发现底栏只有 48pt 命中范围，补齐 80pt 整格后定向通过。随后检查热力图真实可见性，修复零距离拖拽拦截纵向滚动：点击选日与带阈值的横向拖动分开处理。含热力图可见性断言的最终定向测试 1 通过、0 失败。
- 新增场景验证：五个按钮 80pt 高且不侵入底部 Home 安全区；共享标题居中、根页无返回；前后一天、时长单位切换；竖向滚到 13×7 热力图；清理取消后阅读历史保留；关于及版本可滚到。
- 最后再次验证阅读配置/放弃修改、模拟生成与阅读全流程、卡片/偏好/搜索切书，3 通过、0 失败。测试全部使用隔离目录和模拟 AI，没有真实模型调用或费用。
- 最终 Debug/Release 均通过 Codex Build iOS Apps 的 XcodeBuildMCP CLI 构建，无编译警告或错误。实际目标为已启动的 Moshu iPhone 18 Pro / iOS 27.0。安装、语义观察、触控及截图均走插件 CLI / simctl；没有 Computer Use、鼠标或键盘焦点操作。
- 在同一模拟器检查阅读未配置与已配置分流、五个主页面、长页滚动和卡片翻页。另实测增强对比度：山景/纸纹隐藏，底栏与圆形按钮实色回退；实测深色外观，并恢复浅色、默认对比度。

本轮证据为 issue 附件中的原生截图及验证包。包内保留测试 JSON（包含中途失败及后续定向通过记录），不以截图替代功能测试，也不把旧构建截图当作最终 Release 截图。

未做帧时间或能耗测量，不声明已达到某个 FPS。未实际运行 iOS 17，减弱透明度分支由源码及最低部署编译覆盖；真机签名与真实 AI 服务仍是上述验证边界。Noto Serif SC 随包字体约 25.1MB，是本轮主要新增资源体积。

## 2026-10-27 纸纹与磨砂质感复验

在 `971940f` 的结构和行为上精修材质：共享卡片及四选一选项改用标准 Material 叠半透纸色、静态纤维和细高光边；系统 Liquid Glass 仍限定底栏与既有小控件。同一宣纸资源改为 768×768／3x，去除色偏并保持 256pt 平铺；页头延续纸纹。底缘山景提高对比、扩大显示范围并保留顶部羽化。没有改 IA、文案、路由、卡片尺寸或业务逻辑。

- 同机 iPhone 18 Pro／iOS 27.0，Codex Build iOS Apps 的 XcodeBuildMCP CLI 完成最终 Debug、Release 构建，无警告或错误。最终 Release 已重新安装并普通启动。没有 Computer Use。
- 本轮 UI 定向回归 3 通过、0 失败、0 跳过：五页切换与错题队列；模拟生成、阅读、翻译、理解题与生词表；80pt 底栏、图表选日/单位/纵向滚动、13×7 热力图和清理取消。Core/App 历史结果见上文，本轮没有重复执行。
- 三张并排图来自同机旧版 `971940f` 与新版 Debug 的同一套隔离夹具。单词选项顺序由原有随机逻辑决定。只等比缩放并添加图外标签，未修改截图内容；另保留最终 Release 五页原生截图。
- 已检查阅读已配置/未配置分流、深色外观与增强对比度截图。增强对比度隐藏山景/纸纹，卡片、底栏与小控件恢复实色。结束恢复浅色与默认对比度。减弱透明度及 iOS 17 实际运行仍未验证。
- 普通 Release 重装启动后，学习进度、收藏、移除记录、阅读历史、当前词书、偏好及 AI 配置的字段哈希与开工前一致。仅保存比较布尔值，不导出用户数据或密钥；启动次数与学习时长不参与比较。

质感是否达到锁定图由本轮附件复审，不以 UI 测试通过替代视觉验收，也未测量 FPS、能耗或真机性能。纸纹 PNG 从约 77KB 增为约 789KB。
