# Changelog

## 1.5.1

- **Drawer apps no longer show an icon while their switch is off.** macOS keeps a list of the icons each app's switch covers. When a helper inside an app draws an icon, that list can end up holding only the helper, so the app's own icon ignores the switch. IconDrawer now puts missing icons back on the list and checks again every two seconds. Seen with ChatGPT, and possible with any app that uses a helper.

## 1.5.0

### Fixed

- **The menu bar no longer gets stuck over full-screen apps.** When the timer hid an icon while its own popover was open, macOS lost track of the popover. After that happened twice to the same app, the menu bar stayed visible in full screen. An icon now stays until its panel closes.
- **Icons land on the side of ID you chose.** macOS files the position of an ad hoc signed app under its executable name, and some apps under a helper's identifier. IconDrawer assumed the app's own identifier, so icons could land on the wrong side.
- **Drawer apps no longer drop out of the drawer** when macOS switches them off.
- One app missing from the macOS list no longer blocks hiding and showing every other icon.
- Logging out, restarting or shutting down no longer puts every icon back in the menu bar when Open at Login is on.

### Added

- Manage Apps lists apps that are off in macOS, so you can move them into the drawer.
- The drawer marks apps that are not running.

### Internal

- Source split by responsibility. Tests split into groups that run at the same time.

## 1.4.12

- Dismisses the drawer menu when its window vanishes or the Space changes.
