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
- Right-click the ID icon to choose several apps or drag checked rows into order. **Manage Apps** also offers Quick Add.
- Keep the normal macOS layout, or opt in to placement beside the ID icon.
- No account, analytics, network client, Accessibility permission or Screen Recording permission.

<img src="docs/picker.png" width="300" alt="The native picker showing three checked apps with drag handles and one unchecked app">

*The actual picker rendered with sample data.*

## Build and test

Use an Apple silicon Mac with the macOS 27 SDK, Xcode and Swift 6. The local build runs the isolated regression suite first. It has no third-party dependencies. From the project directory, run

```sh
bash build.sh
open build/IconDrawer.app
```

This produces a locally signed development build. There is no published binary or Homebrew tap yet. Keep macOS security checks enabled. Quit other menu bar managers before testing. Use one installed copy and move it to Applications before enabling Open at Login.

## First launch

1. Choose **Later** to explore without granting access, or **Choose File** to set up the drawer. Confirm the selected file is `group.com.apple.controlcenter.plist`. IconDrawer uses this file to read the app list and change icon visibility.
2. Check the apps you want to hide and click **Done**. Start with one nonessential app. Open the ID icon and select it to bring its icon back.
3. Optional — choose **IconDrawer → Show Icons Next to IconDrawer** and select `com.apple.MenuBar.plist`. This saves preferred positions to the left of ID. With two slots, selecting A, B, then C gives `A ID`, `B A ID`, then `B C ID`. You can also Command-drag the ID icon closer to the clock to make room on a notched screen.

## Compatibility and recovery

This is a preview for macOS 27. The code uses two undocumented preference formats. Apple may change either format. System controls such as Wi-Fi and battery are excluded. The app manages visibility by application, so several icons from one app may appear together.

Notch detection estimates room using the ID icon position and an allowance per icon. Standard placement is controlled by macOS. Wide items, multiple displays and changes to the active screen can affect placement. If space looks tight, the ID tooltip suggests moving ID closer to the clock. The estimate does not reduce your chosen limit.

After a temporary read failure, the app keeps its recovery list and retries every 30 seconds. If access is lost, reopen the ID icon to choose the file again. Quit normally to restore the visibility of items IconDrawer hid. If a crash or system update leaves an icon hidden, use **System Settings → Menu Bar → Allow in the Menu Bar**. Command-drag an icon to change its saved position.

To remove IconDrawer, disable Open at Login, then choose **IconDrawer → Restore Icons and Reset Drawer → Reset and Quit** and move the app to Trash. See [privacy details](PRIVACY.md) for what persists.

[Release checks and known test gaps](docs/RELEASE.md) · [MIT license](LICENSE)
