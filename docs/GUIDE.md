# User guide

[First launch](#first-launch) · [Manage Apps and macOS](#manage-apps-and-macos-menu-bar-controls) · [Compatibility](#compatibility) · [Recovery](#recovery) · [Uninstall](#uninstall)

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

## Compatibility

This is a preview for macOS 27. The code uses two undocumented preference formats. Apple may change either format. System controls such as Wi-Fi and battery are excluded. The app manages visibility by application, so several icons from one app may appear together.

Notch detection estimates room using the chosen position and an allowance per icon. macOS controls final layout. Wide items, multiple displays and changes to the active screen can affect placement. If space looks tight, the ID tooltip suggests moving ID closer to the clock. The estimate does not reduce your chosen limit.

IconDrawer checks the saved switches every two seconds. It re-hides drawer icons that become enabled outside a reveal. An app can be allowed without showing an icon. macOS can leave an icon off its app's switch when the app uses a helper, so the icon shows while the switch is off. For drawer apps, IconDrawer corrects this within about two seconds.

## Recovery

After a temporary app-list read failure, the app keeps its recovery list and retries every 30 seconds. If access is lost, reopen the ID icon to choose the file again. Quit normally to show every drawer icon again. Logging out, restarting or shutting down keeps them hidden if Open at Login is on. With it off, they are restored so nothing stays hidden without IconDrawer. If a crash or system update leaves an icon hidden, use **System Settings → Menu Bar → Menu Bar Controls**. Command-drag an icon to change its saved position.

## Uninstall

To remove IconDrawer, disable Open at Login, then choose **IconDrawer → Restore Icons and Reset Drawer → Reset and Quit** and move the app to Trash. See [privacy details](PRIVACY.md) for what persists.
