#!/bin/bash
# Usage: ./build.sh && sudo ./install.sh
# Re-run any time to update. Settings and the Slack webhook are kept.
set -e
[ "$(id -u)" = 0 ] && [ -n "$SUDO_USER" ] || { echo "Run with sudo."; exit 1; }
src=$(cd "$(dirname "$0")" && pwd)
dir="/Library/Application Support/dexamfetamine"
old="/Library/Application Support/stay-awake"
plist=/Library/LaunchDaemons/com.local.dexamfetamine.plist
app=/Applications/Dexamfetamine.app
[ -d "$src/build/Dexamfetamine.app" ] || { echo "Run ./build.sh first."; exit 1; }

for label in com.local.stay-awake com.local.dexamfetamine; do
  if launchctl print "system/$label" >/dev/null 2>&1; then
    launchctl bootout "system/$label"
    sleep 2
  fi
done

# The folder and script belong to root. Only the settings and webhook files
# belong to the user, so the menu bar app can edit them without a password.
install -d -o root -g wheel -m 755 "$dir"
install -o root -g wheel -m 755 "$src/dexamfetamine.sh" "$dir/dexamfetamine.sh"
if [ ! -e "$dir/slack-webhook" ]; then
  if [ -f "$old/slack-webhook" ]; then cp "$old/slack-webhook" "$dir/slack-webhook"
  else touch "$dir/slack-webhook"; fi
fi
[ -e "$dir/settings.conf" ] || touch "$dir/settings.conf"
chown "$SUDO_USER" "$dir/slack-webhook" "$dir/settings.conf"
chmod 600 "$dir/slack-webhook"
chmod 644 "$dir/settings.conf"

install -d -m 755 /usr/local/bin
install -o root -g wheel -m 755 "$src/dexamfetamine" /usr/local/bin/dexamfetamine

# Remove the first version, which was called stay-awake.
rm -rf "$old"
rm -f /Library/LaunchDaemons/com.local.stay-awake.plist /var/log/stay-awake.log

install -o root -g wheel -m 644 "$src/com.local.dexamfetamine.plist" "$plist"
launchctl bootstrap system "$plist"

pkill -x Dexamfetamine || true
rm -rf "$app"
cp -R "$src/build/Dexamfetamine.app" "$app"
chown -R "$SUDO_USER" "$app"
echo "Installed. Log: /var/log/dexamfetamine.log"
