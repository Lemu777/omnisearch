# omnisearch 引擎细则

## 引擎锚点与风控特征（实测于 2026-12，GFW 环境）

### bing
- 请求：`https://www.bing.com/search?q=<enc>&count=N&setlang=<lang>`
- **必须** `-L -c jar -b jar`：不跟随重定向会拿到 ~175B 的挑战/跳转页。
- 解析：`<h2><a ... href="URL">TITLE</a></h2>`；snippet 不稳定，v1 只取 title+URL。
- 风控特征：页面极小（<10KB）或无 `b_algo` 类名且无 `<h2` → parse.py 退出码 3。
- 频控：连续高频后返回正常壳但 0 结果 → 同样按降级处理。

### sogou
- 请求：`https://www.sogou.com/web?query=<enc>`，直连可达（CN 网络）。
- 解析：页内嵌 `<script id="data-*" type="application/json">{...}</script>`，字段
  `url/title/content/showUrl/date`；title/content 可能含 `<em>` 与
  `<!--red_beg-->`标记，parse.py 统一清洗。
- 风控特征：返回壳页无 JSON 块（间歇发生，重试或换引擎）。
- 链接相对跳转（/link?url=）偶现：当前版本原样输出；上游 302 后落真实 URL，
  Agent 引用时若 4xx 就换下一条。

### ddg（html.duckduckgo.com）
- GFW 内不可达（curl rc=35/000），海外环境首选之一。
- 解析：兜底抓全部 `<a href="http...">`，过滤 duckduckgo.com 自身链接。
- 无 key、无 cookie、对 UA 宽容。

### searxng（自建）
- `SEARXNG_URL=https://your-searx` 后 `--engines searxng`。
- 解析：`<h3><a href>...</a></h3>`（默认主题）；自建实例零风控，聚合质量最佳。

## 新增引擎指南

1. `parse.py` 加分支：输入=原始 HTML（stdin），输出=`url\ttitle\tsnippet` 行；
   清洗统一走 `clean()`（去 `<em>`/注释标记/unescape/压空白）。
2. 结构性失败（风控页）用退出码 3 显式声明，让上层打 DEGRADED 而非静默空结果。
3. `search.sh` 加 `fetch_<engine>()` 函数与 engines case 白名单。
4. 用真实页面回放验证：`curl ... > /tmp/x.html && python3 parse.py <engine> < /tmp/x.html`。

## 已知取舍

- snippet：sogou 有完整摘要；bing v1 无（锚点不稳）。要摘要质量优先把 sogou 放前位。
- 无 JS 渲染：所有引擎按静态 HTML 抓取，不执行 JS；SPA 型结果站覆盖不到。
- 合并去重以 URL 归一为键（去尾斜杠），同一文章不同参数视为不同条目（保守，避免误合并）。
