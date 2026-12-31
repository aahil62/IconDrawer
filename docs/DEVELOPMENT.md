# Development

## Build and test

Use an Apple silicon Mac with the macOS 27 SDK, Xcode and Swift 6. There are no third-party dependencies.

```sh
bash build.sh
```

This compiles the app, runs every test group at the same time, then puts a locally signed `IconDrawer.app` in `build/`. The build stops if a test fails. Tests use temporary files and a separate defaults suite, never your real settings. They need a logged-in Mac session.

## Layout

```
Sources/App       state, launch, timers, setup
Sources/MenuBar   reading and writing macOS menu bar data
Sources/UI        the ID menu and Manage Apps
Tests             independent test groups
Resources         Info.plist and the app icon
scripts           icon drawing, signed release and Homebrew cask
docs              guide, privacy, development and release notes
```

| File | Contents |
| --- | --- |
| `App/IconDrawer.swift` | App state, launch, the two-second check, hiding, recovery and quit |
| `App/IconDrawer+Reveal.swift` | Timers, pause, limits and placement of revealed icons |
| `App/IconDrawer+Setup.swift` | First launch, file access, Open at Login and reset |
| `App/main.swift` | Entry point |
| `MenuBar/TrackedApps.swift` | Reads and writes the macOS list of menu bar apps and their On/Off flags |
| `MenuBar/MenuLayout.swift` | Saved icon positions and the placement math |
| `MenuBar/Parts.swift` | Finds an app's running helpers, so its switch covers all of its icons |
| `MenuBar/Panels.swift` | Detects an app's open menu or panel, so its icon is not hidden underneath it |
| `UI/IconDrawer+Menu.swift`, `UI/DrawerRow.swift` | The ID icon and its menu |
| `UI/IconDrawer+Picker.swift`, `UI/AppPicker.swift` | Manage Apps |

## Rules to keep

Every change to `applyHidden` must keep two rules: record a hide in the recovery list before writing it, and never hide an icon whose panel is open. See the [changelog](../CHANGELOG.md) for why.

For signed releases and known test gaps, see the [release checklist](RELEASE.md).
