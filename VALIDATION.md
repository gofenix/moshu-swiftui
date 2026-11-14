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

## 2026-10-27 分轮精修与可用性回归

以 `c11141d` 为开工基准，先完成视觉层并保存第一轮同机截图/并排图，再调整安全区山景与底栏玻璃染色。实现细节见 `PAPER_STYLE.md`；功能、文案、路由及数据口径保持不变，卡片圆角、阴影、字重及评审指定的排版按清单调整。

- App 测试最终 **9 通过、0 失败**，包括检查 CoreText 实际解析的 Noto Serif SC 字重轴：正文 400、强调 500、展示字 200，且使用捆绑中文字体。首次新增断言未处理 CoreText 省略默认轴的行为；修正为读取字体的默认轴元数据后全目标复测通过。一次过窄过滤未选中测试（0 项），没有计作通过。
- UI 最终 **6 个场景通过**：五页/错题队列、卡片翻页/偏好/切书、底栏/图表/清理取消、完整分类与设置底部、系统降低透明度、长释义换行。前四项同批通过，后两项分别定向通过。设置保留滚动，关于、来源与版本能完整滚到且不被底栏覆盖，没有声明默认字号下所有内容一屏展示。
- 系统降低透明度测试通过 Settings 的真实开关设为 1，切回 App 截图，再恢复原值。系统把整行标为 Switch，但点击行中心无效；早期两次验证因此失败，改为点击该 AX 行的右侧控件并等待值变化后通过。未使用 App 环境变量模拟系统开关。
- 长释义使用 Debug 独立目录夹具中的 `aboveboard`：完整释义自然换行，实际高度大于 30pt，位于底栏上方。Release 不含该夹具；没有为截图修改真实词书或用户记录。
- 同一 Moshu iPhone 18 Pro／iOS 27.0 拍摄浅色、深色、增强对比度、降低透明度四种外观。普通页头透出共用背景；增强对比度隐藏纸纹/山景并保留分隔，降低透明度恢复不透明卡片与 chrome。

截图对照保留完整原图，只做等比并排和图外标签。`moshu-locked-*` 用于材质对照，其中已经否决的示例文案、数据与导航不恢复。部分截图状态栏出现系统「返回设置」，来自跨 App 验证；不是墨书主 Tab 的返回按钮。

本轮未重复执行 Core 测试、真实 AI、iOS 17 runtime 或性能测量。此前边界继续有效。验证包保留中途失败和最终复测结果，不将分批结果表述为一次全量运行。

最终 Release 构建、安装、普通启动及五页截图完成，无编译警告或错误。全部 UI 操作通过 XcodeBuildMCP CLI、XCTest 或 simctl，未使用 Computer Use。完成后恢复浅色、默认对比度和原降低透明度设置，清除状态栏时间覆盖。最终学习进度、收藏、移除记录、阅读历史、当前词书、偏好及 AI 配置字段哈希均与本轮开工前一致。

## 2026-10-27 版心学习页脚

基于评审提供的 `mastery-meta-line.patch`，将计时涨满的熟悉度条替换为固定底缘的一行纸面文字。正常四选一与卡片共用，错题与空队列隐藏；正文按字号留出独立空间。评分计时、题型和队列业务实现未修改。

- 本轮 UI **4 个场景分批通过**：五页/错题队列；长释义；页脚稳定/卡片回看；听音/拼写。首次检查发现测试错误地假设回看会倒退队列位置，按既有插入重试机制修正后页脚场景通过：回看前一个词时实际仍处队列第 2 张，总数从 16 变为 17。没有为迎合计数改业务逻辑。
- 同词首次观察后 0／8／18 秒的 AX 标签、队列值和页脚位置一致。三张截图的实际时间差为 0.00／8.00／17.99 秒。切卡片后仍显示同一状态与位置；自动化检查页脚不覆盖选项，并位于底栏上方。
- 听音/拼写回归暴露此前磨砂背景重构遗漏的整行命中范围：短英文选项中心空白处点击无效。补充选项的 contentShape 后，该场景定向通过；确认键盘显示时拼写确认按钮与页脚不重叠。前两次失败及最终通过报告均保留。
- VoiceOver 元素保留掌握状态，并附「队列第几张、当前共几张」。这是 AX 属性检查，未声称完成真人 VoiceOver 听读验收。计数取当前队列的 index/count，补题、回看插入及既有队列裁剪会改变它，不代表固定课次总量。

Core、App 测试本轮未重跑，之前结果见上文；学习评分源码保持不变。截图来自同一 Moshu iPhone 18 Pro／iOS 27.0，UI 自动化使用隔离夹具，没有真实模型请求或学习数据写入。

另外检查了页脚在深色、增强对比度、accessibility-large 字号下的可见性。页脚会随系统字号刷新真实可变字体，并保持一行；较大的题干/选项沿现有滚动区域展示，此项不代表全 App 大字号验收。最后恢复浅色、默认对比度与默认字号 large。最终 Debug、Release 构建均无警告或错误，Release 已重新安装并普通启动；真实进度、收藏、移除记录、阅读历史、词书、偏好及 AI 配置字段哈希与开工前一致。

## 2026-10-28 iOS 27 基线与纸面分层

按用户要求把最低部署版本从 iOS 17 提到 iOS 27，`#available(iOS 26, *)` 分支全部移除，Liquid Glass 成为唯一路径；只保留降低透明度与增强对比度的实色回退（无障碍，不是版本兼容）。`UIScreen.main` 的两处弃用警告改为 `Screen.width`。

内容卡从磨砂材质改为实色纸面（纸色 + 纤维 + 1px 描边 + 一层阴影），释义与选项改用纸面衬线，新增 `Learning.displayMeaning`（全角标点、词性分行）与 `Learning.cjkPunctuation`（选项同口径，英文语境不动）。底栏去掉分隔线与手写高光。

验证记录（同一 Moshu iPhone 18 Pro／iOS 27.0，UDID `CE06378C-DC9D-4468-A4A2-EB24F2D0ECCD`，Xcode 27.1）：

- `swift test --package-path Core`：18 项通过，含新增 `displayMeaningKeepsSensesAndUsesCJKPunctuation`。
- UI 测试分三批定向执行，10 项全部通过：五入口与错题队列、图表与清理确认、页脚稳定性、长释义换行、减弱透明度回退、词书分类与设置可达性、生成阅读、卡片回看与词书切换、听音与拼写、AI 配置校验与放弃。长释义断言按新文案（全角、词性分行）更新后通过。
- Release 构建无警告无错误，安装并普通启动；深色与浅色各截图一张。

边界：未跑全量 UI 单次连跑（分批定向覆盖同一批用例）；未做真人 VoiceOver 听读验收；未测真机签名与真实 AI 服务。

## 2026-11-07 · Kami 界面改版

当前设计见 `DESIGN.md`。本轮在 `codex/kami-redesign` 上修改五个入口的视觉层；Core、AppModel、LearningSession、AudioService、Info.plist 和发布工程配置没有修改。

### 本机验证与边界

- 本机 Xcode 26.6 / iOS Simulator 26.5，无法直接运行仓库要求的 iOS 27。将代码复制到 `/tmp/moshu-kami-preview`，只在临时副本中将 Core 的平台与工程部署要求设为 iOS 26，再用 `IPHONEOS_DEPLOYMENT_TARGET=26.5` 编译和运行。原仓库仍为 iOS 27。
- iPhone 17 Pro（402×874pt）与 iPhone 17e（390×844pt）模拟器构建成功；五个页面使用测试夹具，不读取真实学习数据、不请求真实 AI。
- Core：`swift test --package-path Core --scratch-path /tmp/moshu-kami-core-tests`，18 项通过。
- 应用测试 9 项通过，包括真实字体可变字重与学习队列、持久化、隔离配置。
- UI 流程共 13 项分轮通过。首轮 11 项通过、2 项失败：拼写键盘挤占页脚、标题断言取到后台页面。修正键盘布局及当前标题定位后，失败项在 17e 上通过；阅读排版微调后再次通过生成、翻译、理解题、生词表流程；键盘布局经截图精修后再次通过听音与拼写测试。
- 未运行会改变系统设置的 `testSystemReducedTransparencyFallback`。本轮纸面与控件均为实色。
- 独立设置模拟器 appearance=dark 并检查真实深色截图，不能仅凭 `-AppleInterfaceStyle Dark` 的测试名视为深色验收。检查了 17e 深色学习页及 extra-extra-extra-large 字号；长选项在滚动区自然换行，页脚不与选项重叠。检查后恢复 light / large。
- 正文 / 纸底对比度 16.72:1，浅色辅助文字 4.92:1，主按钮 11.51:1；深色辅助文字 9.57:1、主按钮 9.66:1。
- 不包含 iOS 27 SDK 构建、真机签名、真实服务联网、App Store 发布或所有无障碍极端字号的验收。

### 证据

模拟器实拍及三页预览保存在：
`/Users/fenix/.codex/visualizations/2026/11/07/01a1b63a-ac62-7c01-9626-a97f18b55815/moshu-kami/`。

Xcode 测试结果：
- 首轮：`test_sim_2026-11-07T13-51-08-512Z_pid73693_25fe4705.xcresult`。MCP 等待 300 秒超时后，底层 xcodebuild 继续完成，结果按实际日志及 xcresult 判定。
- 两项复测：`test_sim_2026-11-07T13-59-03-450Z_pid73693_e0ad45ff.xcresult`。
- 阅读复测：`test_sim_2026-11-07T14-00-57-599Z_pid73693_cac2db89.xcresult`。
- 最后拼写复测：`test_sim_2026-11-07T14-02-27-761Z_pid73693_9670f242.xcresult`。

以上结果位于本机 `~/Library/Developer/XcodeBuildMCP/workspaces/codeword-fd48d977d326/result-bundles/`。没有提交、推送或发布。


## 2026-11-14 · 正式 iOS 27 环境补验

- 使用用户的 `xcodes` 安装并选择 Xcode 27.2（27B52），许可与首次组件初始化已通过。旧 Xcode 26.6 已删除。
- `xcodes runtimes install 24B8117 --architecture arm64` 完成，安装的是 iOS 27.2 正式运行时。按构建号选择，避免同名 27.2 匹配到候选版。
- iOS 18.6、26.5 运行时与旧 iOS 设备均已清理。新版服务初始化时重新发现的 18.6 资源也已删除；最终 iOS 列表仅有 27.2。watchOS / visionOS 未纳入本轮 iOS 清理。
- 仅保留一台 iPhone 18 Pro（iOS 27.2）用于验证，移除安装时自动创建的其他空白 iOS 设备。
- 原仓库工程与 Core 的最低版本保持 iOS 27，未使用临时降级副本或部署版本覆盖。Xcode 27.2 SDK 的 generic simulator 构建与指定 iPhone 的 build/run 均成功，无编译诊断错误或警告。
- 构建产物：`~/Library/Developer/Xcode/DerivedData/Moshu27Validation/Build/Products/Debug-iphonesimulator/Moshu.app`。启动参数为 `--uitesting --without-ai`，仅使用测试数据。
- 运行截图已确认学习界面正常显示。MCP 的语义 UI 自动化会话创建超时，本轮未重跑完整 UI 流程；本次证据限于正式 27 环境的构建、安装、启动与截图。
- 证据目录沿用本任务 `moshu-kami/`，新增 `ios27-learning.jpg` 与 `ios27-build.log`。MCP 构建日志：`~/Library/Developer/XcodeBuildMCP/workspaces/codeword-fd48d977d326/logs/build_run_sim_2026-11-14T01-16-05-090Z_pid49431_0bb5311e.log`。
- 本次仅补充验证记录，没有修改产品源代码、提交、推送或发布。

## 2026-11-14 · Kami 与远端更新合并验收

- Kami 五页改版与 PR #4 的离线例句资源、PR #5 的拼写键盘修复一起验证。旧设计 PR #2 的历史合入改版分支，当前界面采用 Kami 实现。历史合并前后产品代码树一致。
- Xcode 27.2（27B52），iPhone 18 Pro，iOS 27.2（24B8117）。隔离工作树的产品代码为 `5c3c098`。
- Core 20 项通过，应用状态 9 项和 UI E2E 14 项在同一轮 `xcodebuild test` 中全部通过。UI 覆盖五入口、纠偏与保留队列、听音拼写与键盘避让、卡片边缘手势、词书切换、AI 设置、生成阅读与翻译、理解题、生词表、图表和清理取消。
- 截图复核发现模拟器外观设置与实际 UIKit trait 不同步。设置读为 dark，应用收到 Light，重启模拟器后恢复。深浅色走查改用设备外观 API，并新增纸面截图像素断言。在隔离副本故意保持浅色，深色像素断言失败。恢复正确设置后，两项走查复测通过，截图确认真实深色。复测仅修改测试代码，产品代码与全量验证一致。
- Release 构建及脚本生成的 `Moshu-iPhone-Simulator.zip` 成功。Debug 应用及 Release ZIP 内全部 40 份 contexts JSON 与源码 SHA-256 一致。数据检查为 147033 条、0 问题。
- 图表选中项深色文字改用语义纸色，对比度从 1.91:1 提高到 9.66:1。
- 构建存在 AppIntents 元数据跳过提示，应用状态测试记录 8 条既有音频主线程性能警告。AI 与音频网络使用测试替身，真实服务、实体设备和 VoiceOver 听读验收仍未覆盖。
- 本机证据在 `moshu-kami/combined-e2e/`，含 `full-suite.xcresult`、`appearance-guard.xcresult`、红绿测试日志、五入口截图和最终深浅色截图。Release 模拟器 ZIP 同目录保存。
