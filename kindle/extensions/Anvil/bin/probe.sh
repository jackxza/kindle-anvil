#!/bin/sh
# Read-only check: can this Kindle download from GitHub by itself? Logs to ../log.txt
LOG=/mnt/us/extensions/Anvil/log.txt
{
echo "=== probe $(date)"
echo "firmware=$(cat /etc/version.txt 2>/dev/null | head -1)"
echo "arch=$(uname -m)  hardfloat=$([ -e /lib/ld-linux-armhf.so.3 ] && echo yes || echo no)"
echo "curl=$(command -v curl 2>&1)"
echo "wget=$(command -v wget 2>&1)"
echo "unzip=$(command -v unzip 2>&1)"
echo "sqlite3=$(command -v sqlite3 2>&1)"
echo "wifi=$(lipc-get-prop com.lab126.wifid cmState 2>&1)"
if command -v curl >/dev/null 2>&1; then
  echo "https test:"
  curl -sS -m 20 -o /dev/null -w "http=%{http_code}\n" https://api.github.com/ 2>&1
fi
echo "=== end"
} >> "$LOG" 2>&1
