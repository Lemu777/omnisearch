#!/usr/bin/env python3
"""omnisearch 解析器: 引擎原始 HTML → 标准结果行 (url\\ttitle\\tsnippet)
用法: parse.py <engine> < raw.html
引擎: bing(h2锚点) | sogou(内嵌JSON块) | ddg(lite表格) | searxng(HTML锚点)
"""
import sys, json, re, html as H

def clean(s: str) -> str:
    s = re.sub(r"<!--.*?-->", "", s, flags=re.S)
    s = H.unescape(s)
    s = re.sub(r"</?(?:em|b|strong|mark)[^>]*>", "", s)
    return re.sub(r"\s+", " ", s).strip()

def emit(url, title, snip):
    if not url or not title:
        return
    print(f"{url}\t{clean(title)}\t{clean(snip or '')}")

raw = sys.stdin.read()
engine = sys.argv[1] if len(sys.argv) > 1 else ""

if engine == "sogou":
    for m in re.finditer(r'<script[^>]*type="application/json"[^>]*>\s*(\{.*?\})\s*</script>', raw, re.S):
        try:
            d = json.loads(m.group(1))
        except Exception:
            continue
        if d.get("url") and d.get("title"):
            emit(d["url"], d["title"], d.get("content", ""))

elif engine == "bing":
    for m in re.finditer(r'<h2[^>]*><a[^>]+href="([^"]+)"[^>]*>(.*?)</a></h2>', raw, re.S):
        emit(m.group(1), m.group(2), "")
    if not re.search(r"b_algo", raw) and "<h2" not in raw:
        sys.exit(3)  # 3=风控页/无结果结构,供上层判降级

elif engine == "ddg":
    for m in re.finditer(r"<a[^>]+href=\"(https?://[^\"]+)\"[^>]*>(.*?)</a>", raw, re.S):
        u = m.group(1)
        if "duckduckgo.com" in u:
            continue
        emit(u, m.group(2), "")

elif engine == "searxng":
    for m in re.finditer(r'<h3><a[^>]+href="([^"]+)"[^>]*>(.*?)</a></h3>', raw, re.S):
        emit(m.group(1), m.group(2), "")

else:
    sys.exit(2)  # 未知引擎
