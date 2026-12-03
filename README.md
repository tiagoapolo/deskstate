# DeskState

**Every window, back where you left it.** DeskState is a free, open-source menu bar app for macOS. It saves your
workspace (apps, window positions, browser tabs and display layout) and puts it all back in one
click, with a hotkey, or automatically when your Mac wakes or a monitor is plugged in.

It is not a tiling manager. It sits alongside Rectangle, Magnet or the macOS tiling built into Sequoia and later.

## Features

- **Workspaces.** Save the current arrangement under a name and restore it later. Saving under an existing name replaces it.
- **Choose the apps.** When saving, every running app is listed with a switch; turn off the ones that don't
  belong. You can change this later under *Choose Apps*: apps that are off stay saved but aren't restored,
  and updating the workspace keeps leaving them out.
- **App relaunch.** Apps that aren't running are launched before their windows are placed.
- **Browser tabs.** Tabs are saved per window and reopened in their own windows. Supported browsers: Safari, Chrome,
  Edge, Brave, Chromium and Vivaldi. Private and incognito windows are never saved. A window that already holds most of
  a saved window's tabs is reused, not duplicated.
- **Multiple monitors.** Each workspace records its display setup. Windows from a missing display move to a
  replacement or to the main display, scaled so halves stay halves.
- **Full-screen and minimized windows** come back that way.
- **Every Space.** Windows on other Spaces (desktops) are saved too, and restored on the Space they're on.
- **Triggers.** Arm a workspace to restore *on wake* or *when displays connect*. A display rule is a set of
  external monitors that must all be connected (others are ignored) plus, on a MacBook, whether the MacBook itself is
  open, closed or either. It starts as exactly what's connected when you save, and you can edit it later,
  adding newly connected monitors or removing others. When several workspaces match, the most specific
  rule wins. Automatic restores only move windows; they never relaunch apps you quit on purpose.
- **Undo.** The layout from before the last restore is kept, so one click puts it back.
- **Hotkeys.** <kbd>⌃⌘1</kbd> to <kbd>⌃⌘6</kbd> restore the first six workspaces from any app.
- **URL scheme** for Raycast, Alfred, Shortcuts or Stream Deck:

  | Link | Does |
  | --- | --- |
  | `deskstate://restore/Work` | Restore "Work" |
  | `deskstate://restore/Work?mode=layout` | Only move windows of running apps |
  | `deskstate://restore/Work?mode=apps` | Only launch missing apps |
  | `deskstate://restore/<id>` | Restore by id; survives renames (*Copy Restore Link* in the menu) |
  | `deskstate://save/Work` | Save the current layout as "Work" |
  | `deskstate://undo` | Undo the last restore |

- **Liquid Glass UI** on macOS 26 and later, with a translucent-material fallback on macOS 14 and 15.
- **Private.** No account, no network access, no telemetry. Data is a JSON file in
  `~/Library/Application Support/DeskState/workspaces.json`.

## Install

Download `DeskState-<version>.dmg` from [Releases](../../releases), open it and drag DeskState to
Applications.

Preview builds are not notarized by Apple yet, so macOS blocks the first launch. Open DeskState once,
then go to **System Settings › Privacy & Security** and click **Open Anyway**. Or, in Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/DeskState.app
```

On first launch DeskState asks for Accessibility access. With these preview builds, macOS asks again
after each update.

## Requirements

- macOS 14 Sonoma or later (Liquid Glass needs macOS 26)
- Xcode 16 or later to build (Swift 6)

## Build and run

```bash
make test      # unit tests for the core logic
make run       # builds build/DeskState.app and opens it
make install   # copies it to /Applications
make icon      # redraws Resources/AppIcon.icns from scripts/make-icon.swift
make release   # universal app, zip and disk image in dist/ (see scripts/release.sh)
```

The version lives in `VERSION`.

The build script signs with the first *Apple Development* identity in your keychain, or ad-hoc if
there is none. With ad-hoc signing, macOS forgets the Accessibility permission every time you
rebuild. Set `SIGN_IDENTITY` to choose an identity, or `UNIVERSAL=1` for an arm64 + x86_64 build.

## Permissions

| Permission | Why |
| --- | --- |
| **Accessibility** | Read window positions and move windows back. Required. |
| **Automation** (per browser) | Read and reopen tabs. Optional: without it, browser windows are still placed, but tabs are not saved. |

## How it works

- `Sources/DeskStateCore`: pure, unit-tested logic. The data model, display remapping (`DisplayMapper`),
  matching saved windows to open ones (`WindowMatcher`), URL parsing and JSON storage.
- `Sources/DeskState`: the app.
  - `Engine/WindowCapture` reads windows through the Accessibility API (`AXUIElement`).
  - `Engine/RestoreEngine` launches apps, waits for their windows, matches them by title and sets frame,
    minimized and full-screen state.
  - `Engine/BrowserBridge` reads and opens tabs with AppleScript.
  - `System/TriggerMonitor` watches wake and display changes. `System/HotKeys` registers Carbon hotkeys.
  - `UI/` holds the SwiftUI menu bar panel.

All coordinates use the global top-left-origin space shared by Quartz and Accessibility.

## Known limitations and roadmap

- [ ] **Moving windows between Spaces.** Windows on every Space are saved and put back in place, but each
      stays on the Space it's on now: since macOS 14.5 the system ignores requests to move a window to
      another Space (yabai can only do it with System Integrity Protection off). Reaching windows on other
      Spaces uses private calls (`_AXUIElementCreateWithRemoteToken`, SkyLight), as AltTab does; if a
      macOS update removes them, DeskState falls back to the current Space's windows.
- [ ] Firefox and Arc tabs (Firefox has no AppleScript tab access; its session file could be read instead).
- [ ] "Open on restore" list of folders, files and links per workspace.
- [ ] Ask before an automatic restore.
- [ ] Configurable hotkeys and a quick switcher.
- [ ] Shortcuts app actions (App Intents).
- [ ] Sparkle auto-updates and a notarized release build.

## Contributing

Issues and pull requests are welcome. Please run `make test` before sending a change.

## License

[MIT](LICENSE)
