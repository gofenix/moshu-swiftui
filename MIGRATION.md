# 本地数据与旧进度迁移

iOS App 的 Bundle ID 为 `com.codeword.moshu.swiftui`，与 Flutter App 不同，不能穿透另一个 App 的沙盒。界面按原版设置页保留“本地数据”和“清理学习数据”，不额外增加导入、导出或文件浏览入口。

需要迁移时，先从旧 App 取出以下非密钥文件，放入新 App 的「文件 → 我的 iPhone → 墨书 → Moshu → LegacyImport」目录，重新启动即进行一次合并。旧容器的取出方式取决于其原有分发与文件共享配置；此实现不读取真实旧沙盒或旧钥匙串。

```text
codeword_review_state.json
codeword_activity.json
codeword_user_data.json
codeword_learning_preferences.json
codeword_articles.json
```

文件可以不齐。解析前逐字节备份这些文件和当前原生进度到 `Moshu/Backups/<UUID>`。成功保存合并结果后写入 `.legacy-import-completed` 标记；之后启动不会重复导入，清理后的学习数据也不会被旧文件重新带回。解析失败不修改现有进度，不删除来源文件。无需复制 API Key 或发音缓存。

旧版兼容规则在备份副本上执行：用户 schemaVersion 小于 2 或缺失时，复习与活动归零，收藏、移出与选书保留；大于等于 2 时保留已知字段。非 `qwerty_` 复习记录过滤；未知的 `qwerty_` wordId 原样保留。`pendingLearningDataClear` 为 true 时，导入副本完成旧版未完成的学习数据清理，保留当前词书和偏好。日期兼容带／不带时区和微秒；有最近复习日期而没有首次复习日期时，首次日期采用 Unix 纪元。

合并保留较新的复习记录、每日统计最大值，收藏和移出取并集，文章按 ID 去重后保留最新 20 篇；重复合并不会累加统计。词书前缀与文件归属不一致时不改 wordId。新词仍按所选书文件顺序获取，到期复习按去掉 wordId 最末段后的书 ID 归属。

原生文件为 `Moshu/moshu-native.json`，schemaVersion 1 与旧版用户文件的版本号分属不同格式。单文件原子替换，每次有效计分立即保存；清理前先备份，备份失败则停止清理。AI 配置、当前词书、偏好和词音缓存保留。

无法解码的原生 JSON 隔离为带 `.corrupted-` 后缀的副本，保留原始字节后以空数据启动；无法隔离、未知原生 schema 或无法校验时暂停写入。API Key 仅保存在独立的系统钥匙串 service 中，迁移后需在“AI 阅读”重新填写自己的服务配置。测试只使用临时目录、模拟响应及唯一端点的假 Key。
