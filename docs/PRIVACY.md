# Privacy in IconDrawer 1.5

IconDrawer runs locally. Its runtime code contains no analytics, ads, accounts, update checks, crash-reporting service or network client. The app does not request Accessibility, Screen Recording, Input Monitoring, Full Disk Access, administrator rights or a system protection override. It uses its own menu button and the pointer location to identify the active display and dismiss the drawer when the pointer leaves after a selection. Before hiding a revealed icon, it checks the position and size of that app's on-screen windows to see whether its panel is still open. It does not read window titles or contents. It does not install a global keyboard or mouse monitor.

## What the app reads and changes

| Choice | Data and purpose |
| --- | --- |
| Choose File | Reads the list of tracked apps in `group.com.apple.controlcenter.plist`. Changes the `isAllowed` flags inside `trackedApplications` for icons it manages. If an app's own icon or a helper's icon is missing from the list its switch covers, adds it to that app's `menuItemLocations`. The entire encoded array is written back. |
| Placement | Required. Reads and writes the `TrailingItemPreferredPositions` dictionary in `com.apple.MenuBar.plist`. Positions can persist after the app quits. |
| Manage Apps | Uses macOS workspace information to find names, icons, installed paths and running apps. |
| Open at Login | Optional. Registers the app with macOS through Service Management. |

Both files contain other settings. Choosing a file grants access at the file level. The app is not sandboxed, so these choices are not a system-enforced limit on everything the process could read. Inspect [the preference code](../Sources/MenuBar) and [file paths](../Sources/App/main.swift).

## What stays on your Mac

Local preferences under `org.icondrawer.IconDrawer` store selected app identifiers, their order, the auto-hide delay, the visible app limit, the placement target and side, a list of icons to restore, and saved file references called bookmarks. The current timers and pause state live in memory. macOS may independently store standard window, file picker, login and diagnostic information.

**Restore Icons and Reset Drawer** attempts to restore visibility, clears the app's saved list, order, timer, limit and placement settings, and file bookmarks, and quits. It leaves saved menu bar positions and login registration alone. Disable Open at Login separately. If restoration fails, the app keeps the recovery list so you can try again.

## Reporting problems

Report the app version, macOS version, display arrangement and steps to reproduce. Keep preference files, saved bookmarks, complete system logs and identifying screenshots private. For a suspected security problem use a private repository advisory when available. Never post sensitive data to a public issue.
