#!/bin/bash
# Runs as root inside the installer package, next to the files it installs.
# Also used for updates: settings and the Slack webhook are kept.
set -e
src=$(cd "$(dirname "$0")" && pwd)
dir="/Library/Application Support/dexamfetamine"
plist=/Library/LaunchDaemons/com.local.dexamfetamine.plist
app=/Applications/Dexamfetamine.app

# The person at the screen owns the settings. SUDO_USER covers remote installs.
user=$(stat -f %Su /dev/console)
if [ "$user" = root ] || [ "$user" = _windowserver ]; then user=$SUDO_USER; fi
[ -n "$user" ] && [ "$user" != root ] || { echo "Log in to the Mac, then install again."; exit 1; }

if launchctl print system/com.local.dexamfetamine >/dev/null 2>&1; then
  launchctl bootout system/com.local.dexamfetamine
  sleep 2
fi

# The folder and scripts belong to root. Only the settings and webhook files
# belong to the user, so the menu bar app can edit them without a password.
install -d -o root -g wheel -m 755 "$dir"
install -o root -g wheel -m 755 "$src/dexamfetamine.sh" "$src/uninstall.sh" "$dir/"
[ -e "$dir/slack-webhook" ] || touch "$dir/slack-webhook"
[ -e "$dir/settings.conf" ] || touch "$dir/settings.conf"
chown "$user" "$dir/slack-webhook" "$dir/settings.conf"
chmod 600 "$dir/slack-webhook"
chmod 644 "$dir/settings.conf"

[ -d /usr/local/bin ] || install -d -m 755 /usr/local/bin
install -o root -g wheel -m 755 "$src/dexamfetamine" /usr/local/bin/dexamfetamine

install -o root -g wheel -m 644 "$src/com.local.dexamfetamine.plist" "$plist"
launchctl bootstrap system "$plist"

pkill -x Dexamfetamine || true
rm -rf "$app"
cp -R "$src/Dexamfetamine.app" "$app"
chown -R "$user" "$app"
launchctl asuser "$(id -u "$user")" sudo -u "$user" open "$app" || echo "Open Dexamfetamine from Applications."
echo "Installed. Log: /var/log/dexamfetamine.log"
