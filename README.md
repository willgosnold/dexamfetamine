# Dexamfetamine

Keeps a MacBook awake when it's useful, from the menu bar. The screen still turns off and locks as usual.

| Situation | Default |
|---|---|
| Plugged in, lid open or closed | Stays awake |
| Unplugged, lid open | Stays awake |
| Unplugged, lid closed | Stays awake for 10 minutes, then sleeps |
| Battery at 20% | Sends one Slack message |
| Battery below 15% | Allowed to sleep |

Every rule can be switched off or adjusted in the menu. Below 5% on battery, sleep is always allowed.

## Install

Needs an Apple silicon Mac and Apple's Command Line Tools (`xcode-select --install`).

```
./build.sh && sudo ./install.sh
open /Applications/Dexamfetamine.app
```

Run the same commands to update. Settings are kept. For battery messages, add a [Slack incoming webhook](https://api.slack.com/messaging/webhooks) from the menu.

To remove everything and restore normal sleep: `sudo ./uninstall.sh`

## How it works

- `dexamfetamine.sh` runs as root from launchd. Every 5 seconds it checks power, lid and battery, and sets `pmset disablesleep`. Apple doesn't document that setting, so a macOS update could break it.
- `app/` is the menu bar app. It edits `settings.conf` in `/Library/Application Support/dexamfetamine`, which the service parses but never executes. The Slack webhook is stored there too, not in this repository.
- When the lid closes, the service turns the display off, which locks the Mac if it's set to require a password immediately. It skips this when an external display is connected.

Log: `/var/log/dexamfetamine.log`. Tests: `./test.sh` simulates each rule without changing any settings.

## Licence

[MIT](LICENSE)
