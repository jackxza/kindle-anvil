#!/bin/sh
# Anvil: rebuild this extension's menu.json (storage, installed apps with sizes, Remove buttons).
# ANVIL_BASE lets the PC test this against a fake Kindle folder. On the Kindle it is /mnt/us.
BASE="${ANVIL_BASE:-/mnt/us}"
EXT="$BASE/extensions/Anvil"
PK="$EXT/packages"
OUT="$EXT/menu.json"
TMP="$EXT/menu.json.tmp"
mkdir -p "$PK"

# 1234 (KB) -> "1.2 MB"
fmt() {
  kb=${1:-0}
  if [ "$kb" -ge 1024 ]; then echo "$((kb / 1024)).$(( (kb * 10 / 1024) % 10 )) MB"; else echo "$kb KB"; fi
}
clean() { printf '%s' "$1" | tr -d '"\\'; }
size_kb() { s=$(du -sk "$1" 2>/dev/null | cut -f1); echo "${s:-0}"; }
pkg_kb() {
  total=0
  while IFS= read -r p; do
    [ -z "$p" ] && continue
    kb=$(size_kb "$BASE/$p")
    total=$((total + kb))
  done < "$1"
  echo "$total"
}

# free / used space (last line of df: ... total used avail use% mount)
set -- $(df -k "$BASE" 2>/dev/null | tail -n 1)
n=$#
if [ "$n" -lt 4 ]; then set -- 0 0 0 0 0 0; n=$#; fi
eval "FREE_KB=\${$((n - 2))}; USED_KB=\${$((n - 3))}"
case "$FREE_KB" in ''|*[!0-9]*) FREE_KB=0;; esac
case "$USED_KB" in ''|*[!0-9]*) USED_KB=0;; esac

{
printf '{ "items": [ { "name": "Anvil", "priority": -996, "items": [\n'
printf '  { "name": "Refresh list", "priority": 1, "action": "bin/refresh.sh", "exitmenu": false, "refresh": true },\n'
printf '  { "name": "Storage: %s used, %s free", "priority": 2, "action": "bin/noop.sh", "exitmenu": false },\n' "$(fmt "$USED_KB")" "$(fmt "$FREE_KB")"

# ---- apps installed with Anvil (removable) ----
printf '  { "name": "Installed apps", "priority": 3, "items": [\n'
first=1
for f in "$PK"/*.txt; do
  [ -f "$f" ] || continue
  name=$(basename "$f" .txt)
  cname=$(clean "$name")
  sz=$(fmt "$(pkg_kb "$f")")
  [ "$first" -eq 0 ] && printf ',\n'
  first=0
  printf '   { "name": "%s - %s", "items": [ { "name": "Remove %s (frees %s)", "action": "bin/remove.sh", "params": "%s", "exitmenu": false, "refresh": true } ] }' "$cname" "$sz" "$cname" "$sz" "$cname"
done
if [ "$first" -eq 1 ]; then
  printf '   { "name": "(nothing installed by Anvil yet)", "action": "bin/noop.sh", "exitmenu": false }'
fi
printf '\n  ] },\n'

# ---- everything else (read-only) ----
printf '  { "name": "Other extensions (read-only)", "priority": 4, "items": [\n'
first=1
for d in "$BASE"/extensions/*/ "$BASE"/koreader/; do
  [ -d "$d" ] || continue
  n=$(basename "$d")
  label=$n
  if [ "$d" = "$BASE/koreader/" ]; then
    label="koreader (app files)"
  elif grep -qx "extensions/$n" "$PK"/*.txt 2>/dev/null; then
    continue
  fi
  [ "$first" -eq 0 ] && printf ',\n'
  first=0
  printf '   { "name": "%s - %s", "action": "bin/noop.sh", "exitmenu": false }' "$(clean "$label")" "$(fmt "$(size_kb "$d")")"
done
if [ "$first" -eq 1 ]; then
  printf '   { "name": "(none)", "action": "bin/noop.sh", "exitmenu": false }'
fi
printf '\n  ] },\n'

printf '  { "name": "Check Wi-Fi tools (writes log)", "priority": 5, "action": "bin/probe.sh", "exitmenu": false }\n'
printf ' ] } ] }\n'
} > "$TMP" && mv "$TMP" "$OUT"
