#!/bin/bash
# Usage: sudo dexamfetamine uninstall   Removes everything and restores normal sleep.
[ "$(id -u)" = 0 ] || { echo "Run with sudo."; exit 1; }
launchctl bootout system/com.local.dexamfetamine 2>/dev/null
sleep 2
pmset -a disablesleep 0
pkill -x Dexamfetamine
rm -f /usr/local/bin/dexamfetamine /Library/LaunchDaemons/com.local.dexamfetamine.plist /var/log/dexamfetamine.log
rm -rf "/Library/Application Support/dexamfetamine" /Applications/Dexamfetamine.app
echo "Removed. Normal sleep is back."
