#!/usr/bin/env bash
# omnisearch: 多引擎并行搜索聚合 + 静默降级
# 用法: search.sh <query> [--limit N] [--engines bing,sogou,ddg,searxng] [--json] [--timeout S]
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

QUERY=""; LIMIT=8; ENGINES="bing,sogou"; JSONOUT=0; TIMEOUT=10
while [ $# -gt 0 ]; do
  case "$1" in
    --limit) [ $# -ge 2 ] || { echo "FATAL: --limit 需要值" >&2; exit 2; }; LIMIT="$2"; shift 2 ;;
    --engines) [ $# -ge 2 ] || { echo "FATAL: --engines 需要值" >&2; exit 2; }; ENGINES="$2"; shift 2 ;;
    --json) JSONOUT=1; shift ;;
    --timeout) [ $# -ge 2 ] || { echo "FATAL: --timeout 需要值" >&2; exit 2; }; TIMEOUT="$2"; shift 2 ;;
    *) QUERY="$1"; shift ;;
  esac
done
[ -n "$QUERY" ] || { echo "用法: search.sh <query> [--limit N] [--engines bing,sogou,ddg,searxng] [--json] [--timeout S]" >&2; exit 2; }
[[ "$LIMIT" =~ ^[1-9][0-9]*$ ]] || { echo "FATAL: --limit 需为正整数" >&2; exit 2; }
[[ "$TIMEOUT" =~ ^[1-9][0-9]*$ ]] || { echo "FATAL: --timeout 需为正整数" >&2; exit 2; }
# 引擎去重(保序),防同名后台 job 互写
ENGINES="$(printf '%s' "$ENGINES" | tr ',' '\n' | awk '!seen[$0]++' | paste -sd, -)"
command -v python3 >/dev/null 2>&1 || { echo "FATAL: 需要 python3" >&2; exit 2; }

UA="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36"
ENC="$(python3 -c "import urllib.parse,sys;print(urllib.parse.quote_plus(sys.argv[1]))" "$QUERY")"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT TERM INT

fetch_bing()    { curl -m "$TIMEOUT" -sL -c "$WORK/b.ck" -b "$WORK/b.ck" -A "$UA" "https://www.bing.com/search?q=$ENC&count=$((LIMIT+4))&setlang=${OMNISEARCH_LANG:-en}"; }
fetch_sogou()   { curl -m "$TIMEOUT" -sL -A "$UA" "https://www.sogou.com/web?query=$ENC"; }
fetch_ddg()     { curl -m "$TIMEOUT" -sL -A "$UA" "https://html.duckduckgo.com/html/?q=$ENC"; }
fetch_searxng() { [ -n "${SEARXNG_URL:-}" ] || return 9; curl -m "$TIMEOUT" -sL -A "$UA" "$SEARXNG_URL/search?q=$ENC"; }

for eng in ${ENGINES//,/ }; do
  case "$eng" in bing|sogou|ddg|searxng) ;; *) echo "DEGRADED: 未知引擎 $eng" >&2; continue ;; esac
  ( fetch_"$eng" > "$WORK/$eng.raw" 2>/dev/null; echo $? > "$WORK/$eng.rc" ) &
done
wait

for eng in ${ENGINES//,/ }; do
  [ -f "$WORK/$eng.rc" ] || { echo "DEGRADED: $eng 无响应" >&2; continue; }
  rc="$(cat "$WORK/$eng.rc")"
  if [ "$rc" != 0 ] || [ ! -s "$WORK/$eng.raw" ]; then
    echo "DEGRADED: $eng 不可达(curl rc=$rc)" >&2; continue
  fi
  python3 "$DIR/parse.py" "$eng" < "$WORK/$eng.raw" > "$WORK/$eng.parsed" 2>/dev/null
  prc=$?
  [ $prc = 0 ] && [ -s "$WORK/$eng.parsed" ] || { echo "DEGRADED: $eng 页面无可解析结果(解析 rc=$prc,可能触发风控)" >&2; continue; }
done

# 合并去重(URL 归一:去尾斜杠) — 按引擎声明顺序保序
OMNISEARCH_ORDER="$ENGINES" python3 - "$WORK" "$LIMIT" "$JSONOUT" <<'PYEOF'
import sys, os, json
work, limit, as_json = sys.argv[1], int(sys.argv[2]), sys.argv[3] == "1"
order = [e.removesuffix(".parsed") for e in os.environ.get("OMNISEARCH_ORDER", "").split(",") if e]
seen, out = set(), []
for eng in (order or [f.removesuffix(".parsed") for f in sorted(os.listdir(work)) if f.endswith(".parsed")]):
    p = os.path.join(work, eng + ".parsed")
    if not os.path.exists(p):
        continue
    for line in open(p, encoding="utf-8", errors="replace"):
        parts = line.rstrip("\n").split("\t")
        if len(parts) < 2:
            continue
        url, title = parts[0], parts[1]
        snip = parts[2] if len(parts) > 2 else ""
        key = url.rstrip("/").lower()
        if key in seen or len(url) < 12:
            continue
        seen.add(key)
        out.append({"url": url, "title": title, "snippet": snip, "source": eng})
out = out[:limit]
if not out:
    print("ALL_SOURCES_FAILED", file=sys.stderr); sys.exit(1)
if as_json:
    print(json.dumps(out, ensure_ascii=False, indent=2))
else:
    for i, r in enumerate(out, 1):
        print(f"{i}. {r['title']}")
        print(f"   {r['url']}")
        if r["snippet"]:
            print(f"   {r['snippet'][:160]}")
PYEOF
exit $?
