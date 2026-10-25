# 本地数据与旧进度迁移

此 iOS App 的 Bundle ID 为 `com.codeword.moshu.swiftui`，与旧 App 不同。iOS 不允许直接穿透另一 App 的私有容器。先将旧版的以下文件复制到「文件」可选的同一文件夹，再在设置中选择「导入旧版墨书文件夹」：

```text
codeword_review_state.json
codeword_activity.json
codeword_user_data.json
codeword_learning_preferences.json
codeword_articles.json
```

无需提供钥匙串、密钥或发音缓存。文件可不齐；缺失字段采用默认值。导入前先逐字节复制上述文件及当前原生进度到自动备份，解析成功后显示预览，用户确认后才合并提交。取消、解析失败或保存失败都不替换当前学习数据，来源文件始终不改。

旧版兼容规则在备份副本上执行：用户 schemaVersion 小于 2 或缺失时，复习与活动归零，收藏、移出与选书保留；大于等于 2 时保留已知字段。非 `qwerty_` 复习记录过滤；未知的 `qwerty_` wordId 原样保留。`pendingLearningDataClear` 为 true 时，导入副本完成旧版未完成的学习数据清理，保留当前词书和偏好。日期兼容带／不带时区和微秒；有最近复习日期而没有首次复习日期时，首次日期采用 Unix 纪元。

合并保留较新的复习记录、每日统计最大值，收藏和移出取并集，文章按 ID 去重后保留最新 20 篇；重复导入不会重复累加。词书前缀与文件归属不一致时不改 wordId。新词仍按所选书文件顺序获取，到期复习按去掉 wordId 最末段后的书 ID 归属。

原生文件位于「文件 → 我的 iPhone → 墨书 → Moshu → moshu-native.json」。同目录 `Backups` 保存导入和清理前快照。导出原生备份不包含 Key，可通过「导入原生备份」恢复。原生 JSON 使用 schemaVersion 1，与旧版用户文件的版本号分属不同格式。

单个原生文件原子替换，避免多文件清理留下半套进度；每次有效计分立即保存。清理前先备份，备份失败则停止清理；清理保留 AI、当前词书、偏好和词音缓存。无法解码的原生 JSON 隔离为带 `.corrupted-` 后缀的副本，保留原始字节后以空数据启动；无法隔离、未知原生 schema 或无法校验时暂停写入并提示修复。旧文件解析失败会保留备份并拒绝导入。

API Key 不随旧 JSON 导入。新 App 使用独立钥匙串 service，地址与模型随原生配置保存；请在新 App 手动配置自己的服务。所有验证只使用临时夹具与唯一地址的假 Key，不访问真实用户的旧文档目录或真实 Key。
