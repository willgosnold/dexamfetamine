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

You need an Apple silicon Mac running macOS 14 or later, and an admin password.

1. Install Apple's Command Line Tools, if you don't have them: `xcode-select --install`
2. Download, build and install:

   ```
   git clone https://github.com/willgosnold/dexamfetamine.git
   cd dexamfetamine
   ./build.sh && sudo ./install.sh
   open /Applications/Dexamfetamine.app
   ```

3. Click the pill icon in the menu bar to change the rules. It opens at login from then on.

To make sure closing the lid locks your Mac, go to System Settings → Lock Screen and set "Require password after screen saver begins or display is turned off" to **Immediately**.

To update, run `git pull`, then `./build.sh && sudo ./install.sh`, and open the app again. Your settings are kept.

## Slack messages (optional)

Click the pill icon, then **Set up…** next to Slack, and follow the steps there:

1. Click **Open Slack** (or use [this link](https://api.slack.com/apps?new_app=1&manifest_json=%7B%22display_information%22%3A%7B%22name%22%3A%22Dexamfetamine%22%2C%22description%22%3A%22Tells%20you%20when%20your%20Mac%27s%20battery%20is%20low%22%7D%7D)). Pick your workspace, then **Next** and **Create**.
2. In the sidebar, open **Incoming Webhooks** and switch it on.
3. Click **Add New Webhook** and choose where messages should go.
4. Copy the webhook URL, go back to Dexamfetamine and click **Paste and Save**. It sends a test message straight away.

Some workspaces need an admin to approve the app first. Treat the webhook URL like a password: anyone who has it can post to that channel.

## Command line and coding agents

Everything in the menu can also be done with `dexamfetamine`, so an agent can change settings for you:

```
dexamfetamine status
dexamfetamine set lid-closed-minutes 60
dexamfetamine help
```

`dexamfetamine help` explains every setting, with examples and things to watch out for, so an agent needs no other context. `status --json` gives machine-readable output. If a change would put the Mac to sleep straight away with the lid closed, it's refused unless you add `--force`, so an agent you're using remotely doesn't cut you off by accident.

To let agents find it on their own, add the skill in `skills/dexamfetamine`, for example with the [`skills` CLI](https://github.com/vercel-labs/skills): `npx skills add willgosnold/dexamfetamine -g`. Then you can just ask one to keep your Mac awake for an hour.

## Uninstall

From the project folder, run `sudo ./uninstall.sh`. This removes everything and restores normal sleep.

## How it works

- `dexamfetamine.sh` runs as root from launchd. Every 5 seconds it checks power, lid and battery, and sets `pmset disablesleep`. Apple doesn't document that setting, so a macOS update could break it.
- `app/` is the menu bar app and `dexamfetamine` is the command line tool. Both edit `settings.conf` in `/Library/Application Support/dexamfetamine`, which the service parses but never executes. The Slack webhook is stored there too, not in this repository.
- When the lid closes, the service turns the display off, which locks the Mac if it's set to require a password immediately. It skips this when an external display is connected.

Log: `/var/log/dexamfetamine.log`. Tests: `./test.sh` (the rules) and `./test-cli.sh` (the command line tool) don't change any real settings.

## Licence

[MIT](LICENSE)
