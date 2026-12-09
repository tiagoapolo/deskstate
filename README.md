<p align="center">
  <img src="docs/icon.png" width="96" alt="DeskState icon">
</p>

<h1 align="center">DeskState</h1>

<p align="center"><b>Every window, back where you left it.</b><br>
A free, open-source menu bar app for macOS.</p>

<p align="center">
  <a href="https://tiagoapolo.github.io/deskstate/"><b>Website</b></a> ·
  <a href="https://github.com/tiagoapolo/deskstate/releases/latest"><b>Download</b></a>
</p>

---

Save your apps, windows, browser tabs and displays as a workspace. Restore them in one click.

Works alongside Rectangle, Magnet and macOS tiling.

## Features

- **Workspaces**: save, restore, undo.
- **Apps**: pick which apps belong. Missing ones are relaunched.
- **Browser tabs**: Safari, Chrome, Edge, Brave, Chromium, Vivaldi.
- **Displays**: windows from a missing monitor move to the ones you have.
- **Every Space**: full-screen and minimized windows too.
- **Auto-restore**: on wake, or when your monitors connect.
- **Keep up to date**: saves on its own when a monitor disconnects, you lock the Mac or log out.
- **Hotkeys**: <kbd>⌃⌘1</kbd> – <kbd>⌃⌘6</kbd>.
- **Links**: `deskstate://` for Raycast, Alfred, Shortcuts.
- **Updates**: installs new versions from the menu bar, signed and notarized.
- **Private**: no account, no telemetry. The only network request is a daily update check, which you can turn off.

## Install

1. Download the `.dmg` from [Releases](../../releases).
2. Drag DeskState to Applications.
3. Open DeskState from Applications. You can return to the panel from Finder or the desk icon in the menu bar.
4. Allow **Accessibility** when asked.

Requires macOS 14 Sonoma or later. From 1.2.0 on, DeskState updates itself: it checks once a day
and asks before installing. Settings › Updates turns that off or installs updates automatically.

<details>
<summary>Permissions</summary>

| Permission | Why |
| --- | --- |
| Accessibility | Read and move windows. Required. |
| Automation (per browser) | Save and reopen tabs. Optional. |

</details>

<details>
<summary>URL scheme</summary>

| Link | Does |
| --- | --- |
| `deskstate://restore/Work` | Restore "Work" |
| `deskstate://restore/Work?mode=layout` | Only move windows |
| `deskstate://restore/Work?mode=apps` | Only launch missing apps |
| `deskstate://save/Work` | Save the current layout as "Work" |
| `deskstate://undo` | Undo the last restore |

</details>

## Build

Needs Xcode 16 or later.

```bash
make run       # build and open
make test      # run unit tests
make install   # copy to /Applications
make release   # universal .zip and .dmg in dist/
```

## Contribute

Contributions are welcome.

1. Fork the repo and create a branch.
2. Make your change and run `make test`.
3. Open a pull request with a short description.

Found a bug or have an idea? [Open an issue](../../issues).

**Good places to start**

- Firefox and Arc tab support
- Ask before an automatic restore
- Configurable hotkeys
- Shortcuts app actions

<details>
<summary>Project layout</summary>

| Path | What |
| --- | --- |
| `Sources/DeskStateCore` | Tested core logic: model, display mapping, window matching, storage |
| `Sources/DeskState/Engine` | Reads windows, restores them, handles browser tabs |
| `Sources/DeskState/System` | Hotkeys, wake and display triggers, Spaces, updates (Sparkle) |
| `Sources/DeskState/UI` | SwiftUI menu bar panel |
| `docs/` | Website (GitHub Pages) and `appcast.xml`, the update feed |

</details>

## License

[MIT](LICENSE)
