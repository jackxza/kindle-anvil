#!/bin/sh
# Log the current ad state (no changes, no reboot). Logs to ../log.txt
LOG=/mnt/us/extensions/DisableAds/log.txt
{
echo "=== status $(date)"
echo "adunits=$(ls -ld /var/local/adunits 2>&1)"
echo "adunit.viewable=$(sqlite3 /var/local/appreg.db 'select value from properties where name="adunit.viewable";' 2>&1)"
echo "wifi=$(lipc-get-prop com.lab126.wifid cmState 2>&1)"
} >> "$LOG" 2>&1
