import AppKit

let app = NSApplication.shared
if let id = Bundle.main.bundleIdentifier,
  let existing = NSRunningApplication.runningApplications(withBundleIdentifier: id)
    .first(where: {
      $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && !$0.isTerminated
    })
{
  existing.activate()
  exit(0)
}
let groups = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Group Containers")
let delegate = IconDrawer(
  prefs: .standard,
  store: Store(
    file: groups.appendingPathComponent(
      "group.com.apple.controlcenter/Library/Preferences/group.com.apple.controlcenter.plist")),
  layout: MenuLayout(
    file: groups.appendingPathComponent(
      "com.apple.MenuBar/Library/Preferences/com.apple.MenuBar.plist"))
)
app.delegate = delegate
app.run()
