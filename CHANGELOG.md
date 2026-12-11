# Changelog

## 1.4.0

- A new look for every page, built around a map of each saved layout: your displays where they stand,
  with each app's icon where its windows go. The map shows on the home page, on a workspace's page,
  while you choose apps, and when you save.
- Each workspace on the home page has two labeled buttons, **Restore Everything** and **Move Windows
  Only**. The row itself no longer restores when clicked, and every button now reacts to the pointer.
- A workspace is renamed from its own **Rename** row, so typing on its page no longer changes the name.
- Messages such as "Restored" or "Couldn't open Slack" appear at the bottom of every page, including
  Settings and long pages, instead of below the fold. Saving and restoring read as one plain sentence.
- Text and icons are easier to read in light and dark mode, and nothing is smaller than 11 pt.
- Pages fade instead of sliding when Reduce Motion is on, and buttons and the pieces of each row have
  VoiceOver labels.
- The window that opens from the Dock or Finder is translucent like the menu bar panel.

## 1.3.0

- DeskState shows in the Dock and in Command-Tab, so you can switch to it like any other app. Its
  icon in the menu bar stays. Clicking the Dock icon opens the panel in a window.

## 1.2.0

- DeskState updates itself. It checks for a new version once a day and, when there is one, shows it
  at the top of the panel; **Update** shows what's new and installs it. Your workspaces and
  permissions stay as they are.
- Settings › Updates: check now, turn off the daily check, or download updates in the background
  and install them when DeskState quits.
- Updates are downloaded from the project's GitHub releases, signed with the project's key and
  notarized by Apple. Coming from 1.1.0 or earlier, download this version once by hand.

## 1.1.0

- Keep a workspace up to date on its own. Turn on **Keep Up to Date** on a workspace, and its layout
  is saved when a display disconnects, the Mac locks or sleeps, or you log out, restart or shut down.
  The layout is saved into the workspace made for the displays it was on, so unplugging at your desk
  saves your desk workspace, and plugging back in restores it.
- Apps that weren't open keep their saved windows. Browser tabs are saved only for workspaces that
  keep tabs, and only from browsers DeskState is already allowed to control.
- Choose which of these moments save in Settings, and undo a workspace's last automatic update from its page.
- Apps saved together in Split View are restored side by side, each in its half of the display, when
  one of them has left the split. macOS can't put a window back into a full-screen Space, so they
  come back as normal windows. A split that is still intact is left alone.
- Each workspace on the home page has two buttons: ▶ restores everything (opens apps and tabs, then
  moves windows), and the windows button only moves the windows of apps that are already open.
- Opening DeskState from Finder or Applications, even while it's already running, shows its panel in
  a window, with a tip the first time pointing to the desk icon in the menu bar. Launching at login
  still starts quietly in the menu bar.

## 1.0.0

- Choose whether to save browser tabs when saving or updating a workspace. Without them, a restore
  brings browser windows back in place without reopening pages.

## 0.0.1 — first preview

- Save the current layout as a workspace: apps, window positions and sizes, minimized and full-screen
  state, browser tabs and display layout. Choose which apps belong when saving, and change it later.
- Restore in one click, with <kbd>⌃⌘1</kbd>–<kbd>⌃⌘6</kbd>, or through `deskstate://` links. Missing apps
  are relaunched, and the last restore can be undone.
- Restore automatically on wake, or when a chosen set of monitors connects (optionally only with the
  MacBook open or closed).
- Windows on every Space are saved and restored in place.
- Browser tabs for Safari, Chrome, Edge, Brave, Chromium and Vivaldi.
- Liquid Glass menu bar panel on macOS 26, translucent fallback on macOS 14 and 15.
