# Flutter 页面对应

界面基准为本机 codeword 的 `03ec93a6`，入口 `apps/codeword/lib/main.dart`，页面位于 `apps/codeword/lib/screens`。SwiftUI 只替换实现，不另加首页、导航、模式分段器、统计概览或设置功能。原 Flutter 仓库没有修改；用于运行截图的工作副本仅调整了 Xcode 27 的模拟器编译参数。

| 原版 | SwiftUI 对应 | 保持的布局、文案与流程 |
| --- | --- | --- |
| `main.dart` 的 HomeShell | `App/MoshuApp.swift` | 单词、阅读、图表、词书、设置五个固定底栏；全宽 Material 风格导航条及原图标；切换页面保留学习队列。 |
| `learning_session_screen.dart` | `App/LearnView.swift` | 无额外顶栏、计数或分段器；右上圆形模式开关；题目和选项按 3/4/6 比例布局；四类题型、500/240ms 答题反馈、正确答案详情、加入收藏、移除该词、继续；卡片竖向跟手、翻页与回看、18 秒掌握指示。 |
| `reading_screen.dart` | `App/ReadingView.swift`、`App/ArticleBodyView.swift` | 未配置时只显示“连接你自己的 AI”；已配置时显示今日阅读和阅读记录；独立选择目标词、生成、书成及开始阅读页面；正文目标词黄色下划线与释义底部弹层；阅读器底部朗读、生词表、翻译；阅读理解与本地历史。 |
| `stats_screen.dart` | `App/StatisticsView.swift` | 学习统计、今日行动、当前词书掌握、近 14 天答题数/时长、前后日期切换、90 天学习节奏；数字与说明照原文。掌握分布区域保持原版当前呈现的留白和图例。 |
| `discovery_screen.dart` | `App/BooksView.swift` | 当前词书横卡、首字书封、搜索词书或分类、横向分类按钮、分组列表、当前标记与已学/待复习计数；选择即开始该词书。 |
| `settings_screen.dart`、`ai_settings_screen.dart` | `App/SettingsView.swift` | 偏好设置说明、高级题型、AI、数据、关于、版本；AI 独立页面、服务商底部选择、API Key、Model、高级 Base URL、验证并保存、未保存修改确认和清空配置；清理数据确认原文及保留项相同。 |

`App/FlutterDesign.swift` 按 `packages/lib_ui/lib/src/tokens.dart` 和 `theme.dart` 复制纸色渐变、青铜按钮、圆角、间距和字号。共享标题栏 52 点、内容两侧 24 点、原底栏 80 点；Libre Baskerville 字体、Material Icons 字形及 iOS App 图标使用原资源，未重新绘制。字体许可随包保留。

阅读候选词跨词书读取，按到期时间、当日学习和最近复习排序；初选至少 6 个、最多 10 个（总候选不足时取全部），换批保留到期词。旧 wordId 的词书归属和找不到原词书时跳过的行为仍遵循 Flutter，不改写既有 ID。AI 验证使用所选模型发送 `Reply OK`、最多 4 token 的请求；测试全部通过假响应执行。

对照附件为同一台 iPhone 18 Pro 上运行两套 App 的实际截图，五页均使用空学习进度、默认编程词汇和未配置 AI。截图的时钟、选项随机顺序和系统返回提示不属于页面设计差异。SwiftUI 与 Flutter 各自的文字栅格化、阴影、系统弹层及转场插值仍由各自渲染器生成，不将其宣称为逐像素相同。

## 玻璃材质

按 Build iOS Apps 的 `swiftui-liquid-glass` 技能审查后，仅替换原版玻璃所在的 chrome 材质：

| Flutter | SwiftUI | 材质与边界 |
| --- | --- | --- |
| `GlassAppBar` | `PageHeader` | 原 52 点标题行及顶部安全区，系统 `glassEffect`，不添加交互效果。 |
| `GlassBottomBar` | `FloatingBar` | 原 24 点圆角、8 点内边距及外边距，系统 `glassEffect`，不添加交互效果。 |
| `AppGlassIconButton` | `GlassIconButton` | 原 44 点圆形模式/发音按钮，系统 `.glass` 按钮样式。 |
| 大发音按钮的 `AppGlassSurface` | `largePlay` | 原 120 点圆形，系统 `glassEffect`，仅这个可点击的表面启用 `interactive()`。 |

每个主页面和导航目标各自使用一个 `GlassEffectContainer`，同页共存的玻璃共享容器；保留已挂载但隐藏的其他主页面，避免将它们的材质叠到当前标题上。没有新增玻璃内容卡片，五个底栏依旧是原版的全宽导航条；青铜主按钮、纸张卡片、卡片学习中的普通发音按钮维持原样。没有使用形态变换或添加导航动画。

iOS 26 起使用系统玻璃。iOS 17–25、降低透明度或增强对比度时，使用实色 `Theme.surface` 与描边回退；增强对比度时提高描边对比。删除旧的系统设计兼容模式声明，让系统玻璃正常工作。布局数值、文案、图标、路由和业务逻辑没有修改。材质更新的前后五页截图使用同机、同一份本地进度；系统时钟和随机选项顺序可能不同。

回归中还补全了词书列表原有整行按钮的点击区域：空白部分现在与文字、图标一样响应选择，不改变页面或切书流程。实现参考 Apple 的 [自定义视图玻璃材质指南](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views)。
