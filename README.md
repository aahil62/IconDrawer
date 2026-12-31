<p align="center"><img src="IconDrawer.png" width="104" alt="IconDrawer app icon"></p>

# IconDrawer

Keep a few Mac menu bar apps out of sight until you need them. Click the ID icon, choose an app, and its own icon comes back for ten seconds by default. The app keeps running.

**macOS 27 · Apple silicon · MIT · Source preview**

[Privacy and permissions](PRIVACY.md) · [Build and test](#build-and-test) · [Compatibility](#compatibility-and-recovery)

![Illustration of the ID icon revealing two apps and hiding them independently](docs/demo.gif)

*Illustrated walkthrough with fictional apps. Timing is compressed.*

## Why use it?

- Choose **IconDrawer → Auto-Hide After** to set the delay for new reveals from 3 to 120 seconds. Each app has its own timer.
- Choose **IconDrawer → Visible Apps** to set the maximum number shown at once. The default is two. Reducing the limit hides the oldest unpaused apps first. When the limit is full, a new app takes the oldest unpaused app’s slot.
- Select several apps without reopening the drawer. A checkmark shows which apps are revealed. Use the pause or play control beside a checked app to pause or resume its timer. Move out of the drawer to dismiss it.
- Choose **Manage Apps…** or right-click ID. Check apps to add them, uncheck to remove them, and drag checked rows to reorder. Click **Done** to save.
- An icon stays while its own menu or panel is open, then hides within about two seconds of closing.
- Reveal apps to the left of ID by default, or choose either side of another menu bar item.
- No account, analytics, network client, Accessibility permission or Screen Recording permission.

<img src="docs/picker.png" width="300" alt="The native picker with apps grouped as In Drawer, Allowed in Menu Bar and Off in macOS">

*The actual picker rendered with sample data.*

## Build and test

Use an Apple silicon Mac with the macOS 27 SDK, Xcode and Swift 6. The local build runs the isolated regression suite first. It has no third-party dependencies. From the project directory, run

```sh
bash build.sh
open build/IconDrawer.app
```

This produces a locally signed development build. There is no published binary or Homebrew tap yet. Keep macOS security checks enabled. Quit other menu bar managers before testing. Use one installed copy and move it to Applications before enabling Open at Login.

## First launch

1. Choose **Choose Files** and confirm `group.com.apple.controlcenter.plist` for visibility, then `com.apple.MenuBar.plist` for placement. Both files are required. **Later** leaves setup unfinished.
2. Check the apps you want to hide and click **Done**. Click ID, then an app to reveal it.
3. The default is **Left of IconDrawer**. With two slots, choosing A, B, then C gives `A ID`, `B A ID`, then `B C ID`.
4. For a different position, choose **ID → IconDrawer → Placement**, pick a target and choose its left or right side. The nearest slot fills first. Changing placement returns active icons to the drawer. The next reveal uses your choice.

Targets come from saved macOS positions. Apps in the drawer cannot serve as targets. If a running app has no saved position, try Command-dragging its icon once. If its position disappears or the app quits, new reveals fall back to the left of ID. System items can retain saved positions while hidden.

## Manage Apps and macOS Menu Bar Controls

| Your choice | Manage Apps | Menu bar |
| --- | --- | --- |
| Turn on an app outside the drawer in macOS | Unchecked under **Allowed in Menu Bar** | The app can show its icon when running |
| Check an app and click Done | Checked under **In Drawer** | Hidden until you reveal it |
| Reveal a checked app | Stays checked and shows **Temporary** or **Auto-hide paused** | Allowed until the timer expires or you resume auto-hide and the timer finishes |
| Uncheck an app and click Done | Returns to **Allowed in Menu Bar** | The app can show its icon again |
| Turn off an app outside the drawer in macOS | Unchecked under **Off in macOS** | Hidden |
| Switch a drawer app on or off in macOS | Stays checked under **In Drawer** | Hidden again within about two seconds |

**For apps in the drawer, IconDrawer decides. For every other app, macOS decides.** Both use the same switch, so an app in the drawer reads as Off in **System Settings → Menu Bar → Menu Bar Controls**. To switch an app off completely, uncheck it in **Manage Apps**, click **Done**, then turn it off in macOS.

## Compatibility and recovery

This is a preview for macOS 27. The code uses two undocumented preference formats. Apple may change either format. System controls such as Wi-Fi and battery are excluded. The app manages visibility by application, so several icons from one app may appear together.

Notch detection estimates room using the chosen position and an allowance per icon. macOS controls final layout. Wide items, multiple displays and changes to the active screen can affect placement. If space looks tight, the ID tooltip suggests moving ID closer to the clock. The estimate does not reduce your chosen limit.

IconDrawer checks the saved switches every two seconds. It re-hides drawer icons that become enabled outside a reveal. An app can be allowed without showing an icon. If macOS draws an icon while reporting it as hidden, IconDrawer cannot detect that discrepancy.

After a temporary app-list read failure, the app keeps its recovery list and retries every 30 seconds. If access is lost, reopen the ID icon to choose the file again. Quit normally to show every drawer icon again. Logging out, restarting or shutting down keeps them hidden if Open at Login is on. With it off, they are restored so nothing stays hidden without IconDrawer. If a crash or system update leaves an icon hidden, use **System Settings → Menu Bar → Menu Bar Controls**. Command-drag an icon to change its saved position.

To remove IconDrawer, disable Open at Login, then choose **IconDrawer → Restore Icons and Reset Drawer → Reset and Quit** and move the app to Trash. See [privacy details](PRIVACY.md) for what persists.

## Code map

| File | Contents |
| --- | --- |
| `Sources/TrackedApps.swift` | Reads and writes the macOS list of menu bar apps and their On/Off flags |
| `Sources/MenuLayout.swift` | Saved icon positions and the placement math |
| `Sources/Panels.swift` | Detects an app's open menu or panel, so its icon is not hidden underneath it |
| `Sources/IconDrawer.swift` | App state, launch, the two-second check, hiding, recovery and quit |
| `Sources/IconDrawer+Reveal.swift` | Timers, pause, limits and placement of revealed icons |
| `Sources/IconDrawer+Menu.swift`, `DrawerRow.swift` | The ID icon and its menu |
| `Sources/IconDrawer+Picker.swift`, `AppPicker.swift` | Manage Apps |
| `Sources/IconDrawer+Setup.swift` | First launch, file access, Open at Login and reset |
| `Tests/main.swift` | Independent test groups. `build.sh` runs them all at once |

Every change to `applyHidden` must keep two rules: record a hide in the recovery list before writing it, and never hide an icon whose panel is open. See the [changelog](CHANGELOG.md) for why.

[Release checks and known test gaps](docs/RELEASE.md) · [MIT license](LICENSE)
