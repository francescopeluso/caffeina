<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/banner-dark.png">
    <img src="assets/banner-light.png" width="560" alt="Caffeina">
  </picture>
</p>

<p align="center">Agent-friendly caffeinate for your Mac, with a native look. Stays awake until your coding agents finish.</p>

---

<p align="center">
  <img src="assets/screenshot-light.png" width="328" alt="Caffeina panel in light mode, awake with a 30 minute timer">
  &nbsp;
  <img src="assets/screenshot-dark.png" width="328" alt="Caffeina panel in dark mode, awake with a 30 minute timer">
</p>

Caffeina replaces `caffeinate -di` with one click. Keep the display on indefinitely, for a set time, or until Claude Code, Codex, opencode and friends finish their work.

- **Toggle** from the menu bar or anywhere with **⌃⌥⌘C**
- **Timers:** 15m, 30m, 1h, 2h, 4h, plus +15
- **Until agents finish:** watches coding agents and lets your Mac sleep two minutes after they go quiet
- **Automation:** stay awake on the power adapter or while chosen apps are open
- **`caffeina` command** for scripts and agent hooks

## Why Caffeina

| Instead of | The catch | Caffeina |
| --- | --- | --- |
| `caffeinate -di` in a terminal | Ties up a terminal tab, shows no state, and stays on until you remember to kill it. | One click in the menu bar, state always visible, ends on its own. Same power assertions, and a `caffeina` command when you still want the shell. |
| Changing Energy settings | A global change you have to undo by hand. Until you do, your Mac never sleeps. | Temporary by design: timers, agent mode and holds all expire, and your settings are never touched. |
| Other keep-awake apps | Timers and "while an app is running" triggers keep the Mac up while your agent sits idle at a prompt. | Watches whether coding agents are actually working (CPU across their process tree, or exact hooks) and lets go two minutes after they stop. |

Native Swift, no dependencies, Liquid Glass on macOS 26, open source.

## Install

1. Download `Caffeina-x.y.z.dmg` from [Releases](../../releases/latest).
2. Open it and drag **Caffeina** into **Applications**.
3. The app is not notarized. On first launch, approve it in **System Settings → Privacy & Security → Open Anyway**, or run:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Caffeina.app
   ```

Requires macOS 26 or later.

## Command line

```sh
ln -s /Applications/Caffeina.app/Contents/MacOS/Caffeina /usr/local/bin/caffeina
```

```
caffeina on | off | toggle | status
caffeina for <minutes>
caffeina agents
caffeina hold <tag> [minutes]
caffeina release <tag|all>
```

## Agent hooks

**Claude Code** (`~/.claude/settings.json`):

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "caffeina hold claude" }] }],
    "PreToolUse": [{ "hooks": [{ "type": "command", "command": "caffeina hold claude" }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "caffeina release claude" }] }]
  }
}
```

**Codex** (`~/.codex/config.toml`):

```toml
notify = ["caffeina", "release", "codex"]
```

Holds expire after 60 minutes unless refreshed, so a crashed agent never keeps your Mac up all night.

## Build

Requires Xcode 26 or later.

```sh
./scripts/build.sh --dmg   # build/Caffeina.app and build/Caffeina.dmg
```

Every push to `main` builds the DMG with GitHub Actions and publishes it as a release.

## License

[MIT](LICENSE)
