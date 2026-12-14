# omnisearch

多引擎网页搜索聚合 + 静默降级 skill。无 API key、无浏览器依赖，bash+curl+python3 标准库即可跑。

## 为什么

Agent 查资料时单一搜索源是单点故障：GFW 内 bing 可达、sogou 可达、ddg/brave 全灭；bing 不跟随重定向只回 175B 挑战页；sogou 偶发返回无数据壳页。本 skill 把这些踩坑固化成：多路并行 → 每路独立超时 → 失败静默降级 → 跨引擎去重合并 → 全败才报错。

## 快速使用

```bash
scripts/search.sh "查询词"                     # 默认 bing+sogou
scripts/search.sh "查询词" --json              # [{url,title,snippet,source}]
scripts/search.sh "查询词" --engines bing,sogou,ddg --limit 15
SEARXNG_URL=https://your-searx scripts/search.sh "q" --engines searxng
```

退出码：0 有结果 / 1 全部源失败 / 2 参数或依赖错误。单引擎失败只打 `DEGRADED:` 到 stderr，不影响交付。

## 实测记录（2026-12，GFW 沙箱）

| 路径 | 结果 |
| --- | --- |
| 在线聚合 bing+sogou（中英查询） | PASS，跨引擎去重生效 |
| 半降级 bing+ddg | PASS，ddg 不可达静默跳过，bing 交付 |
| 全败 engines=ddg | PASS，stderr `ALL_SOURCES_FAILED`，exit 1 |
| JSON 输出 | PASS，合法 JSON 数组 |
| 离线回放解析（真实页面） | PASS，sogou 含 title+url+摘要 |

## 引用规范

结果必须带真实 URL 引用；snippet 是摘要，关键结论点开原文确证；查不到写「未获取」。

## License

MIT
