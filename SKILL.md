---
name: omnisearch
description: "多引擎网页搜索聚合：并行查询 bing/sogou/ddg/searxng（可插拔自建 SearXNG），跨引擎去重按序合并，单引擎失败静默降级不中断主流程，全部失败才报错。输出 title+url+snippet（文本或 JSON）。何时用：Agent 需要查网页资料、环境无内置 WebSearch 工具、网络受限(GFW)需要多路兜底、批量搜索抓取。触发词：omnisearch、搜索、查资料、web search、搜一下、查一下、多引擎搜索。"
display_name: "omnisearch"
visibility: "public"
author: "Lemu777"
homepage: "https://github.com/Lemu777/omnisearch"
repository: "https://github.com/Lemu777/omnisearch"
version: "1.0.0"
---

# omnisearch · 多引擎搜索聚合

> **本质**：搜索可靠性 = 多路独立源 + 每路独立超时 + 失败不传染。任一路成功即可交付，全部失败才失败。
> **铁则**：结果必须带真实 URL；每条结果来自真实引擎响应，不脑补标题。

## TL;DR

```bash
scripts/search.sh "查询词"                    # 默认 bing+sogou, 8条, 文本输出
scripts/search.sh "查询词" --json             # JSON 数组: url/title/snippet/source
scripts/search.sh "查询词" --engines bing,sogou,ddg,searxng
scripts/search.sh "查询词" --limit 15 --timeout 15
```

## 调用契约

| 项 | 约定 |
| --- | --- |
| 退出码 | 0=至少一条结果；1=全部源失败（stderr 有 `ALL_SOURCES_FAILED`）；2=参数/依赖错误 |
| 降级行为 | 单引擎不可达/风控/解析空 → stderr 打 `DEGRADED: <engine> 原因`，继续用其余引擎 |
| 结果排序 | 按引擎声明顺序 + 引擎内排名，跨引擎按 URL 去重（先到先得） |
| 依赖 | bash、curl、python3（仅标准库）；无需任何 API key |

## 引擎与降级链

| 引擎 | 抓取方式 | 解析锚点 | 已实测 |
| --- | --- | --- | --- |
| bing | `-L` 跟随重定向+cookie jar（否则 175B 挑战页） | `<h2><a href>` | ✅ E2E |
| sogou | 直连（CN 友好） | 页内嵌 `<script type="application/json">` 数据块（url/title/content） | ✅ E2E |
| ddg | `html.duckduckgo.com` | 锚点链接 | ⚠️ GFW 下不通，海外可用 |
| searxng | 需 `SEARXNG_URL` env 指向自建实例 | `<h3><a href>` | 未实测（自建后可用） |

**降级链默认序**：bing → sogou（GFW 环境实测可达）。自建 SearXNG 后把 `--engines searxng` 放首位（质量最好且可控）。

**风控信号**：bing 返回极小页面/无 `b_algo`；sogou 返回无 JSON 块的壳页。解析器对此返回空 → 上层判降级，不当作 0 真实结果。

## 引用规范（Agent 用结果时）

1. 每个论断引用具体结果 URL，不用「网上说」。
2. snippet 只是摘要，关键结论点开原文确证；查不到的写「未获取」，不用 snippet 拼凑。
3. 同一事实多引擎结果一致才可高置信；孤证标注。

## 环境变量

| 变量 | 用途 |
| --- | --- |
| `SEARXNG_URL` | 自建 SearXNG 实例地址（启用 searxng 引擎必需） |
| `OMNISEARCH_LANG` | bing 的 `setlang`（默认 en） |
| `OMNISEARCH_ORDER` | 合并优先级（一般不用改，脚本自动按 --engines 顺序） |

## 资源索引

| 文件 | 用途 | 何时读 |
| --- | --- | --- |
| `scripts/search.sh` | 并行聚合入口 | 每次搜索 |
| `scripts/parse.py` | 各引擎解析器（HTML→url/title/snippet） | 新增引擎或改锚点时 |
| `references/engines.md` | 引擎锚点细节、风控特征、新增引擎指南 | 需要扩展引擎时 |
| `test-prompts.json` | 典型测试 prompt | 验证 skill 是否生效 |
