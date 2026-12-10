#!/bin/sh
# Anvil: remove one app that Anvil installed. Argument = package name.
# Only deletes paths listed in packages/<name>.txt, and only under extensions/, documents/, mrpackages/.
# Never touches Anvil itself, Disable Ads, KOReader, MR Installer or the OTA rename tool.
BASE="${ANVIL_BASE:-/mnt/us}"
EXT="$BASE/extensions/Anvil"
PK="$EXT/packages"
LOG="$EXT/log.txt"
name="$1"
{
echo "=== remove '$name' $(date)"
case "$name" in
  ""|*/*|*..*) echo "refusing: bad name"; exit 1;;
esac
f="$PK/$name.txt"
[ -f "$f" ] || { echo "refusing: no Anvil record for '$name'"; exit 1; }
while IFS= read -r p; do
  [ -z "$p" ] && continue
  case "$p" in
    *..*) echo "SKIP (has ..): $p"; continue;;
    extensions/Anvil|extensions/Anvil/*|extensions/DisableAds|extensions/DisableAds/*|extensions/koreader|extensions/koreader/*|extensions/MRInstaller|extensions/MRInstaller/*|extensions/renameotabin|extensions/renameotabin/*)
      echo "SKIP (protected): $p"; continue;;
    extensions/?*|documents/?*|mrpackages/?*) ;;
    *) echo "SKIP (not allowed): $p"; continue;;
  esac
  echo "rm -rf $BASE/$p"
  rm -rf "$BASE/$p"
done < "$f"
rm -f "$f"
echo "done"
} >> "$LOG" 2>&1
sh "$EXT/bin/refresh.sh"
