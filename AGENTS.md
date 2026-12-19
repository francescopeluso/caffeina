# Caffeina

Native macOS menu bar app (Swift 6.2, SwiftUI `MenuBarExtra` window with macOS 26 Liquid Glass, AppKit preferences window, SwiftPM, no dependencies) that keeps the Mac awake: indefinitely, for a set time, or until coding agents go idle. The same binary is the `caffeina` CLI.

## Build

- `swift build` — compile check. Must stay free of errors and warnings under Swift 6 strict concurrency.
- `./scripts/build.sh` — release `build/Caffeina.app`, universal (arm64 + x86_64), ad-hoc signed. `--dmg` also packs `build/Caffeina.dmg` (app + Applications link for drag-to-install).
- `.github/workflows/release.yml` — every push to `main` builds the DMG on a macOS 26 runner and publishes it as a GitHub release tagged `v1.0.<run number>`.
- Verify behaviour with the CLI against the running app (`build/Caffeina.app/Contents/MacOS/Caffeina status`) and `pmset -g assertions | grep '(Caffeina)'`.
- There is no Xcode project and no test target. Do not add one unless asked.

## Layout

| File | Owns |
| --- | --- |
| `Sources/Caffeina/App.swift` | `@main`: CLI dispatch when argv has a command, otherwise the SwiftUI app; status item label; `IconAnimator` (bean fill animation); time formatting |
| `PanelView.swift` | the menu bar panel: palette, `Iridescence` rim, hero with `CupMark` and the neutral time bar, duration chips, agents card, option tiles, footer |
| `Caffeine.swift` | the single `@MainActor @Observable` model: session, holds, auto rules, timer, persistence (`UserDefaults`) |
| `Assertion.swift` | IOKit power assertions (display + system, or system only) |
| `AgentWatch.swift` | `libproc`/`sysctl` scan: finds agent processes by argv basename (or an `aliases` entry: Antigravity is its `language_server` and `agy`, never the Electron app), sums CPU over each agent's process tree. New `defaultNames` are merged into saved lists once, via `agentDefaultsSeen` |
| `CLI.swift` | command parsing on both sides; distributed notifications `app.caffeina.Caffeina.command` / `.reply` |
| `Hotkey.swift` | Carbon global hotkey ⌃⌥⌘C |
| `Bean.swift` | the bean template image for the status item, drawn at any fill level |
| `SettingsView.swift` | `SettingsWindow`: native preferences window (toolbar tabs) hosting SwiftUI grouped forms. While it is open the app switches to `.regular` so the main menu (About, Check for Updates…, Settings…) shows, and back to `.accessory` on close |
| `Updater.swift` | GitHub latest-release check: daily when enabled (notification once per version, click opens the release), on demand from the app menu or Settings (alert) |
| `assets/Caffeina.icon` | Icon Composer icon (Liquid Glass): white fill (dark specialization), bean group = two glass halves with individual lighting, top group = blurred rainbow rim on the inner border. Compiled by `actool` in `scripts/build.sh` |
| `scripts/make-icon.swift` | regenerates the icon layers (`bean-left.png`, `bean-right.png`, `rim.png`); the Icon Composer canvas is the whole tile |

## Rules

- Awake state is derived, never stored: `reason != nil` ⇒ assertion held. Every state change goes through `Caffeine.set`/`hold`/`release` and ends in `apply()`.
- Precedence of reasons: manual session, CLI holds, app rule, power adapter.
- Never keep the Mac awake longer than asked: holds have a TTL, agent mode ends after `agentGraceMinutes` of quiet (user setting, 2 by default).
- The CLI must never execute a command twice: it retries posting, so the app de-duplicates by request id.
- `hold` and `release` print nothing on success; they run inside agent hooks whose stdout can land in the agent's context.
- No third-party packages, no `caffeinate` subprocess, no code comments unless the code is genuinely non-obvious.
- Timers run in `RunLoop` `.common` mode.
- Keep `GlassEffectContainer` spacing below the gap between glass controls, or they merge into one blob.
- No looping symbol effects (the user rejected the blinking steam). Reduce Motion: no rim rotation.
- Keep animated gradient angles modulo 360; huge angles collapse the gradient to one colour.
- Minimum macOS 26. Bundle id `app.caffeina.Caffeina`.

## Design

The panel extends the app icon: white/clear Liquid Glass, espresso ink foreground (`Color.ink`/`Color.onInk`), and a soft rainbow hue (`Iridescence`) only on the panel rim while awake. The hero is the system `cup.and.heat.waves.fill` symbol (`CupMark`), animated with SF Symbol effects; `moon.zzz.fill` when off. Quit is red. No looping animations; springs and SF Symbol effects only.

To look at the panel without clicking the menu bar, host `PanelView` in an `NSPanel` whose content is an `NSGlassEffectView` and grab it with `screencapture -R`. `cacheDisplay` does not render glass.
