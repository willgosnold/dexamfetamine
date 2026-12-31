---
name: dexamfetamine
description: Control when this Mac sleeps, with the dexamfetamine command. Use when the user wants their Mac kept awake (for a while, on battery, or with the lid closed) or allowed to sleep, asks why it did or didn't sleep, or wants to change its low battery Slack alert.
---

# Dexamfetamine

Dexamfetamine is a background service that decides when this Mac may sleep. The `dexamfetamine` command and a menu bar app share its settings.

1. Run `dexamfetamine help` and `dexamfetamine status`. The help is the reference for every setting, limit and safeguard.
2. Make the smallest change that meets the request, with `dexamfetamine set`. Route every sleep change through this command: the service overrides `pmset disablesleep` within seconds.
3. Run `dexamfetamine status` again, then tell the user what changed, from what to what, and when the Mac will now sleep.

If the user asked for something temporary ("for the next hour"), tell them the setting stays until it's changed back, and give the old value.

If a change is refused because it would put the Mac to sleep, the user is probably connected remotely. Ask them before using `--force`.

If the command is missing, the project is at https://github.com/willgosnold/dexamfetamine.
