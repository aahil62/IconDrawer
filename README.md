<p align="center"><img src="Resources/IconDrawer.png" width="104" alt="IconDrawer app icon"></p>

# IconDrawer

Keep a few Mac menu bar apps out of sight until you need them. Click the ID icon, choose an app, and its own icon comes back for ten seconds by default. The app keeps running.

**macOS 27 · Apple silicon · MIT · Source preview**

![Illustration of the ID icon revealing two apps and hiding them independently](docs/images/demo.gif)

*Illustrated walkthrough with fictional apps. Timing is compressed.*

## Features

- Choose **IconDrawer → Auto-Hide After** to set the delay for new reveals from 3 to 120 seconds. Each app has its own timer.
- Choose **IconDrawer → Visible Apps** to set the maximum number shown at once. The default is two. Reducing the limit hides the oldest unpaused apps first. When the limit is full, a new app takes the oldest unpaused app’s slot.
- Select several apps without reopening the drawer. A checkmark shows which apps are revealed. Use the pause or play control beside a checked app to pause or resume its timer. Move out of the drawer to dismiss it.
- Choose **Manage Apps…** or right-click ID. Check apps to add them, uncheck to remove them, and drag checked rows to reorder. Click **Done** to save.
- An icon stays while its own menu or panel is open, then hides within about two seconds of closing.
- Reveal apps to the left of ID by default, or choose either side of another menu bar item.
- No account, analytics, network client, Accessibility permission or Screen Recording permission.

<img src="docs/images/picker.png" width="300" alt="The native picker with apps grouped as In Drawer, Allowed in Menu Bar and Off in macOS">

*The actual picker rendered with sample data.*

## Install

There is no ready-made download yet. Build it on an Apple silicon Mac with Xcode, the macOS 27 SDK and Swift 6:

```sh
bash build.sh
open build/IconDrawer.app
```

Keep macOS security checks enabled. Quit other menu bar managers first. Use one installed copy and move it to Applications before enabling Open at Login. Then follow [First launch](docs/GUIDE.md#first-launch).

**For apps in the drawer, IconDrawer decides. For every other app, macOS decides.** An app in the drawer therefore reads as Off in macOS Menu Bar Controls.

## Documentation

- [User guide](docs/GUIDE.md): setup, placement, macOS switches, recovery and uninstall
- [Privacy and permissions](docs/PRIVACY.md)
- [Development](docs/DEVELOPMENT.md): code layout and tests
- [Changelog](CHANGELOG.md)

[MIT license](LICENSE)
