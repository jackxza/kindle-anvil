#!/bin/sh
# Disable ads (adapted from Marek's disable_ads.sh), hardened. Logs to ../log.txt
LOG=/mnt/us/extensions/DisableAds/log.txt
{
echo "=== run $(date)"
echo "before: adunits=$(ls -ld /var/local/adunits 2>&1)"
echo "before: adunit.viewable=$(sqlite3 /var/local/appreg.db 'select value from properties where name="adunit.viewable";' 2>&1)"
rm -rf /var/local/adunits
rm -rf /mnt/us/.assets
# Placeholder FILE where the ad folder lives, so it can't be re-created as a folder
touch /var/local/adunits
chmod 444 /var/local/adunits
sqlite3 /var/local/appreg.db 'update properties set value = "false" where name = "adunit.viewable";'
echo "after: adunits=$(ls -ld /var/local/adunits 2>&1)"
echo "after: adunit.viewable=$(sqlite3 /var/local/appreg.db 'select value from properties where name="adunit.viewable";' 2>&1)"
echo "rebooting"
} >> "$LOG" 2>&1
sync
sleep 5
reboot
