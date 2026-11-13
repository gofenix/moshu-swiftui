# 语境例句数据（bundled context sentences）

单词复习时"换一个句子重新回忆同一个词"能显著提升记忆效果（Butowska-Buczyńska
et al., PNAS 2024, e2413511121）。这份数据把这件事的原料**离线**做好：每个词
配 1–3 条带中文译文的英文例句，随 app 一起打包，用户不需要配置任何 API Key。

## 数据来源与许可

| 用途 | 来源 | 许可 |
| --- | --- | --- |
| 英中平行句对 | [Tatoeba](https://tatoeba.org/) 导出 `eng_sentences` / `cmn_sentences` / `eng-cmn_links` | CC BY 2.0 FR |
| 繁简转换表 | [OpenCC](https://github.com/BYVoid/OpenCC) `TSCharacters.txt` / `TSPhrases.txt` | Apache-2.0，仅构建期使用 |

Tatoeba 要求署名：每条线索的 `ref` 字段保留原句编号（`tatoeba:<id>`），
`Resources/THIRD-PARTY.txt` 有对应声明。构建用的 dumps 不进入仓库。

## 重建

```sh
./tools/contexts/fetch_inputs.sh /tmp/tatoeba        # 约 120 MB 压缩包
python3 tools/contexts/build_contexts.py \
    --dump /tmp/tatoeba \
    --out Core/Sources/MoshuCore/Resources/contexts \
    --report /tmp/contexts-report.json
python3 tools/contexts/check_contexts.py             # 产物自检，必须 0 problems
```

全量 43 本、160,693 词，单机约 45 秒。

## 产出格式

`Resources/contexts/<bookID>.json`，与词书同名（`_qwerty_index.json` 的 `id`）：

```json
{"qwerty_cet4_00001": [
  {"id": "ctx_1a2b3c4d5e", "text": "I have to go to sleep.", "translation": "我得去睡觉了。", "ref": "tatoeba:12345"}
]}
```

* `text`：英文例句，5–15 词、单句、无数字、无 CJK、无 `--`/省略号/网址；
* `translation`：简体中文译文（OpenCC 繁转简），**必填**，展示在答案页；
* `ref`：`tatoeba:<sentence-id>`，署名用；
* `id`：`ctx_` + `sha1(wordId + text)[:10]`，跨构建稳定，可直接做间隔调度的键。

## 筛选与打分（`build_contexts.py`）

1. 词形匹配：原形 + 常见屈折（`-s/-es/-ed/-ing`、`y→ies`、去 `e` 加 `-ing`、
   双写辅音），命中任意词形即候选；
2. 句级卫生：5–15 词、只有一个句号且以 `.!?` 结尾、无数字/CJK/网址、
   大写占比 ≤ 40%、逗号 ≤ 2；
3. **语义校验（硬门槛）**：中文译文必须包含该词条释义的前两个字。没有译文的
   句对直接丢弃——机器对齐的句对里"beef noodle soup = 牛奶面包鸡蛋"这类错配
   很常见，而错义的语境线索（bank 河岸 vs 银行）比没有线索更有害；
4. 打分：命中释义 +3/条（最多 +6）、7–12 词 +2、目标词不在句首 +1、带引号 −1；
5. 每词最多 3 条，同一词的最长前缀（前三个词）去重，避免三条句子长得一样。

## 当前产出（2024 版 Tatoeba dump）

| 指标 | 数值 |
| --- | --- |
| 词书 / 词条 | 43 本 / 160,693 |
| 有线索的词 | 62,751（**39.05%**） |
| ≥2 条线索的词 | 46,166（73.6% 的有线索词） |
| 线索总数 | 147,033 |
| 产物体积 | 24.5 MB 未压缩 / 8.7 MB gzip |

覆盖率与词表性质强相关：`longman_communication_3000_words` 84.8%、
`2025kaoyanhongbaoshu` 61.0%、`cet4` 63.3%、`ielts` 26.1%、`coca_20000` 30.7%；
纯技术词书很低（`qwerty_javascript` 0%、`rust` 11.1%）——Tatoeba 里没有
"dependency injection" 这类技术语境。

## 已知限制与下一步

* **39% 覆盖**：缺口集中在高频但搭配密集的词与专业术语。下一步用同一个自检
  门槛（`check_contexts.py`）补一条"自撰例句"通道：由我们按批写句子 + 译文，
  进 `tools/contexts/authored/<bookID>.jsonl`，构建时与 Tatoeba 结果合并，
  仍然不经过用户。
* **译文风格**：Tatoeba 的 cmn 句子部分是机翻，个别译文生硬但语义正确；
  自检只能保证释义对齐，不能保证地道。
* **体积**：24.5 MB 直接进包。若要压缩，按 `Resources/contexts/*.json`
  逐本 gzip（8.7 MB），首次加载解压即可，构建脚本加一个 `--gzip` 开关就能出。
* 例句只解决"句子线索"这一项；答案页是否展示译文、是否允许"换一句"
  属于设计文档 `mod152-design.md` 的 P0 范围，本目录只提供数据。
