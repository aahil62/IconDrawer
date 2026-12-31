import AppKit

setbuf(stdout, nil)

let app = NSApplication.shared

// Each group runs in its own process with its own files, so build.sh can run them
// all at once. Usage: check <group>, or check --list
let group = CommandLine.arguments.dropFirst().first ?? "--list"

let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent("IconDrawer.tests." + UUID().uuidString)
// Inside the temporary folder, so nothing is left in ~/Library/Preferences.
let suite = root.appendingPathComponent("prefs").path
let prefs = UserDefaults(suiteName: suite)!
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
let store = Store(file: root.appendingPathComponent("apps.plist"))
let layout = MenuLayout(file: root.appendingPathComponent("positions.plist"))
let delegate = IconDrawer(prefs: prefs, store: store, layout: layout)
delegate.selected = ["a", "b", "c"]
let drawerKey = "status:org.icondrawer.IconDrawer::Drawer"
let anchor = "status:org.example.stationary::Item-0"
var rows: [Any] = ["a", "b", "c"].flatMap { id -> [Any] in
  [["bundle": ["_0": id]], ["isAllowed": true]]
}
rows += [
  ["bundle": ["_0": "off"]], ["isAllowed": false],
  ["bundle": ["_0": "com.apple.system"]], ["isAllowed": true],
]
func data(_ object: Any) throws -> Data {
  try PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)
}
try data(["trackedApplications": try data(rows)]).write(to: delegate.store.file)
try data(["TrailingItemPreferredPositions": [anchor: 440.0, "module:Clock": 0.0]]).write(
  to: delegate.layout.file)
@MainActor func show(_ id: String) {
  delegate.show(id, width: nil, edge: 440)
}
@MainActor func visible() throws -> Set<String> {
  let state = try AppList(store.read())
  return Set(state.indices.keys.filter { state.visible($0) })
}
@MainActor func verify(_ ids: Set<String>, line: Int = #line) throws {
  let visible = try visible()
  precondition(visible == ids, "line \(line) expected \(ids), saw \(visible)")
  let positions = delegate.layout.read()!
  let offsets = ids.compactMap { positions["status:\($0)::Item-0"] }
  if ids.count <= delegate.limit {
    precondition(Set(offsets).count == ids.count && offsets.allSatisfy { $0 > 440 })
  }
  precondition(positions[anchor] == 440 && positions["module:Clock"] == 0)
}
// Each app belongs to one group, even while a managed app is revealed.
@MainActor func verifyPicker(_ inside: Set<String>, _ outside: Set<String>) throws {
  let list = try AppList(store.read())
  precondition(delegate.selected == inside)
  precondition(Set(list.indices.keys) == inside.union(outside).union(["off"]))
  precondition(Set(list.indices.keys.filter { list.visible($0) && !inside.contains($0) }) == outside)
}
@MainActor func offset(_ id: String) -> Double? { layout.read()?["status:\(id)::Item-0"] }
// Hidden drawer apps with both files granted, as after a normal launch.
@MainActor func launched() {
  prefs.set(Data([1]), forKey: "bookmark")
  prefs.set(Data([1]), forKey: "layoutBookmark")
  delegate.saveSelection(["a", "b", "c"], order: ["b", "a", "c"])
  delegate.start()
}
let groups: [(name: String, run: @MainActor () async throws -> Void)] = [
  ("setup", {
    let fresh = IconDrawer(prefs: prefs, store: store, layout: layout)
    precondition(!fresh.hasAccess && !fresh.hasLayoutAccess)
    precondition(fresh.dropdown().item(withTitle: "Set Up IconDrawer…") != nil)
    fresh.recover()
    let untouchedStart = try store.read()
    precondition(untouchedStart == (try? data(rows)))
    prefs.set(Data([1]), forKey: "bookmark")
    precondition(!fresh.hasLayoutAccess)
    fresh.saveSelection(["a"])
    precondition(fresh.dropdown().item(withTitle: "Choose Menu Bar Layout File…") != nil)
    precondition(fresh.selected.isEmpty)
    precondition(fresh.hidden.isEmpty && layout.read()?.count == 2)
    fresh.saveSelection([])
    prefs.set(Data([1]), forKey: "layoutBookmark")
    let noAnchor = MenuLayout.placing(["a"], edge: 262, in: [:])
    precondition(noAnchor == ["status:a::Item-0": 263])
    precondition(MenuLayout.placing(["a"], edge: .nan, in: [:]) == nil)
    print("Fresh preferences and required layout access passed")
  }),
  ("menus", {
    prefs.set(Data([1]), forKey: "bookmark")
    prefs.set(Data([1]), forKey: "layoutBookmark")
    let menu = delegate.dropdown()
    let manage = menu.item(withTitle: "Manage Apps…")!
    precondition(manage.image != nil && manage.preferredImageVisibility == .visible)
    precondition(manage.submenu == nil && manage.action == #selector(IconDrawer.editApps) && manage.target === delegate)
    let options = menu.item(withTitle: "IconDrawer")!.submenu!
    precondition(options.items.first?.action == #selector(IconDrawer.toggleLogin))
    precondition(options.items.last?.action == #selector(IconDrawer.quit))
    let mark = IconDrawer.menuBarIcon()
    precondition(mark.isTemplate && mark.size == NSSize(width: 16, height: 16))
    precondition(mark.tiffRepresentation != nil)
    let placements = options.item(withTitle: "Placement")!.submenu!
    precondition(placements.item(withTitle: "Left of IconDrawer")?.state == .on)
    let targets = ["module:WeatherMenu": 300.0, "module:Battery": 220.0, "module:UserSwitcher": 340.0,
                   "module:Sound": 219.5, drawerKey: 440.0]
    let list = try AppList(store.read())
    let choices = delegate.placementMenu(targets, list: list)
    precondition(choices.item(withTitle: "Profile Switcher") != nil)
    for group in choices.items.dropFirst(2) {
        precondition(group.submenu?.items.map(\.title) == ["Left", "Right"])
    }
    let battery = choices.item(withTitle: "Battery")!.submenu!.item(withTitle: "Right")!
    delegate.setPlacement(battery)
    let saved = IconDrawer(prefs: prefs, store: store, layout: layout)
    let right = saved.placement(targets, edge: 460, list: list)
    precondition(right.offset == 220 && right.right)
    let result = MenuLayout.placing(["a", "b"], edge: right.offset!, right: right.right, in: targets)!
    let first = result["status:a::Item-0"]!
    let second = result["status:b::Item-0"]!
    precondition(220 > first && first > second && second > 219.5)
    precondition(targets.allSatisfy { result[$0.key] == $0.value })
    let missing = saved.placement([drawerKey: 440], edge: 460, list: list)
    precondition(missing.offset == 440 && !missing.right)
    delegate.setPlacement(choices.item(withTitle: "Weather")!.submenu!.item(withTitle: "Left")!)
    let left = delegate.placement(targets, edge: 460, list: list)
    precondition(left.offset == 300 && !left.right)
    delegate.setPlacement(placements.items.first!)
    precondition(delegate.placement(targets, edge: 460, list: list).offset == 440)
    print("Left and right placement, tight spacing, persistence, fallback and default passed")
    precondition(options.item(withTitle: "Restore Icons and Reset Drawer…")?.action == #selector(IconDrawer.forgetAccess))
    delegate.dismissDrawerMenu()
    print("Menu controls and template icon passed")
    print("Drawer menu dismiss without an open menu passed")
  }),
  ("recovery", {
    prefs.set(Data([1]), forKey: "bookmark")
    prefs.set(Data([1]), forKey: "layoutBookmark")
    let broken = try data(["unknown"])
    do {
      _ = try AppList(broken)
      fatalError("Accepted unknown schema")
    } catch CocoaError.propertyListReadCorrupt {}
    let initial = try delegate.store.read()
    do {
      try delegate.store.write(broken, replacing: Data())
      fatalError("Overwrote a concurrent change")
    } catch CocoaError.fileWriteFileExists {}
    let afterConflict = try delegate.store.read()
    precondition(initial == afterConflict)
    precondition(MenuLayout.fits(["a", "b"], width: nil, edge: 440, positions: nil))
    precondition(!MenuLayout.fits(["a"], width: 500, edge: 440, positions: layout.read()))
    precondition(!MenuLayout.fits(["a"], width: 562, edge: nil, positions: nil))
    precondition(MenuLayout.fits(["a","b"], width: 562, edge: 440, positions: layout.read()))
    delegate.saveSelection(["a", "b"], order: ["b", "a"])
    delegate.saveSelection(["a", "b", "c"], order: ["b", "a", "c"])
    let relaunched = IconDrawer(prefs: prefs, store: store, layout: layout)
    precondition(relaunched.selected == ["a", "b", "c"])
    precondition(relaunched.hidden == relaunched.selected)
    precondition(relaunched.prefs.stringArray(forKey: "order") == ["b", "a", "c"])
    delegate.start()
    let good = try store.read()
    try store.write(broken, replacing: good)
    delegate.recover()
    let untouched = try store.read()
    precondition(untouched == broken && delegate.hidden == delegate.selected)
    precondition(delegate.dropdown().item(withTitle: "Retry Now") != nil)
    try store.write(initial, replacing: broken)
    delegate.recover()
    try verify([])
    precondition(delegate.dropdown().item(withTitle: "Retry Now") == nil)
    print("Order persistence and interrupted preference recovery passed")
    precondition(relaunched.applyHidden([]))
    try verify(delegate.selected)
    precondition(delegate.applyHidden(delegate.selected))
    try verify([])
    print("Validation, concurrent change, selection, relaunch and recovery passed")
  }),
  ("picker", {
    launched()
    try verifyPicker(["a", "b", "c"], [])
    delegate.saveSelection(["b", "c"], order: ["b", "c"])
    let unchecked = try AppList(store.read())
    precondition(unchecked.visible("a") && layout.read()?["status:a::Item-0"] == nil)
    try verifyPicker(["b", "c"], ["a"])
    delegate.saveSelection(["a", "b", "c"], order: ["b", "a", "c"])
    try verify([])
    try verifyPicker(["a", "b", "c"], [])
    print("Checking and unchecking move apps between drawer and menu bar")
  }),
  ("external", {
    launched()
    @MainActor func flip(_ id: String, _ visible: Bool) throws {
      let before = try store.read()
      var list = try AppList(before)
      precondition(list.set([id], visible: visible) == [id])
      try store.write(list.encoded(), replacing: before)
    }
    // macOS turns a revealed drawer app off. It stays in the drawer, hidden.
    show("a")
    try verify(["a"])
    try flip("a", false)
    try await Task.sleep(for: .seconds(3))
    try verify([])
    precondition(delegate.selected == ["a", "b", "c"] && delegate.hidden == ["a", "b", "c"])
    precondition(prefs.stringArray(forKey: "order") == ["b", "a", "c"])
    precondition(IconDrawer(prefs: prefs, store: store, layout: layout).selected == ["a", "b", "c"])
    show("a")
    try verify(["a"])
    // The same while paused, noticed by opening the drawer instead of the poll.
    let pinned = NSMenuItem()
    pinned.representedObject = "a"
    delegate.togglePause(pinned)
    try flip("a", false)
    _ = delegate.dropdown()
    precondition(delegate.selected == ["a", "b", "c"])
    show("a")
    try verify(["a"])
    // macOS turns a hidden drawer app on. The drawer hides it again.
    try flip("b", true)
    try await Task.sleep(for: .seconds(3))
    try verify(["a"])
    print("Drawer apps stay in the drawer when macOS switches them on or off")
    // A hide that is missing from the recovery list is adopted, not dropped.
    prefs.set(["b"], forKey: "restore")
    let relaunched = IconDrawer(prefs: prefs, store: store, layout: layout)
    relaunched.recover()
    precondition(relaunched.selected == ["a", "b", "c"] && relaunched.hidden == ["a", "b", "c"])
    precondition(relaunched.applyHidden([]))
    try verify(["a", "b", "c"])
    print("A drawer app that was already off is adopted and can be restored")
  }),
  ("off", {
    // An app that is off in macOS can be picked, and is left alone otherwise.
    launched()
    delegate.saveSelection(["a", "b"], order: ["a", "b"])
    precondition(try! AppList(store.read()).visible("off") == false)
    delegate.saveSelection(["a", "b", "off"], order: ["a", "b", "off"])
    precondition(delegate.selected == ["a", "b", "off"] && delegate.hidden == ["a", "b", "off"])
    delegate.show("off", width: nil, edge: 440)
    precondition(try! visible() == ["c", "off"])
    delegate.saveSelection(["a", "b"], order: ["a", "b"])
    precondition(try! visible() == ["c", "off"])
    print("Apps that are off in macOS can be moved into the drawer")
  }),
  ("missing", {
    // One installed app without an entry must not block the others.
    launched()
    delegate.selected = ["a", "b", "c", "com.apple.finder"]
    precondition(delegate.applyHidden(["a", "c", "com.apple.finder"], silent: true))
    precondition(try! visible() == ["b"])
    precondition(delegate.applyHidden(["b", "com.apple.finder"], silent: true))
    precondition(try! visible() == ["a", "c"])
    print("An installed app without an entry does not block other icons")
  }),
  ("filing", {
    // macOS files icons under the bundle that draws them, or the executable name when ad hoc signed.
    @MainActor func row(_ id: String, _ location: Record) -> [Any] {
      [["bundle": ["_0": id]], ["isAllowed": true, "menuItemLocations": [location]]]
    }
    func binary(_ path: String) -> Record { ["adhocBinary": ["_0": ["relative": path]]] }
    let filed = row("docker", ["bundle": ["_0": "electron.docker"]])
      + row("local", binary("file:///Applications/My%20App.app/Contents/MacOS/My%20App"))
      + row("org.icondrawer.IconDrawer", binary("file:///Applications/IconDrawer.app/Contents/MacOS/IconDrawer"))
      + row("plain", ["bundle": ["_0": "plain"]])
    let list = try AppList(data(filed + rows))
    precondition(list.owners("docker") == ["electron.docker"])
    precondition(list.owners("local") == ["My App"])
    precondition(list.owners("plain") == ["plain"] && list.owners("a") == ["a"])
    let positions = ["status:org.icondrawer.IconDrawer::Drawer": 348.0, "status:IconDrawer::Drawer": 390.5,
                     "status:electron.docker::Item-0": 200.0, "module:Clock": 0.0]
    precondition(delegate.placement(positions, edge: 424, list: list).offset == 390.5)
    // With no saved position for ID, use where it is drawn, not an unrelated entry.
    precondition(delegate.placement(["status:org.icondrawer.IconDrawer::Drawer": 348], edge: 424, list: list).offset == 424)
    let placed = MenuLayout.placing(["docker", "local"], edge: 390.5, owners: list.owners, in: positions)!
    precondition(placed["status:electron.docker::Item-0"] == 391.5 && placed["status:My App::Item-0"] == 392.5)
    precondition(placed["status:docker::Item-0"] == nil && placed["status:local::Item-0"] == nil)
    print("Icons are placed under the name macOS files them")
  }),
  ("parts", {
    // "a" and its helper both draw icons, but macOS lists only the helper. "b" is listed properly.
    func bundle(_ id: String) -> Record { ["bundle": ["_0": id]] }
    func binary(_ path: String) -> Record { ["adhocBinary": ["_0": ["relative": path]]] }
    let program = "file:///Applications/B%20App.app/Contents/MacOS/B%20App"
    @MainActor func listed(_ id: String) throws -> [String] { try AppList(store.read()).owners(id) }
    @MainActor func write(a: [Record], b: [Record]) throws {
      let current = try store.read()
      var list = try AppList(current)
      for (id, locations) in [("a", a), ("b", b)] {
        var row = list.rows[list.indices[id]!] as! Record
        row["menuItemLocations"] = locations
        list.rows[list.indices[id]!] = row
      }
      try store.write(list.encoded(), replacing: current)
    }
    try data(["TrailingItemPreferredPositions": [
      anchor: 440.0, "module:Clock": 0.0, "status:a::Item-0": 300.0, "status:a.helper::Item-0": 310.0,
      "status:B App::Item-0": 320.0, "status:off::Item-0": 330.0,
    ]]).write(to: layout.file)
    delegate.runningParts = { id in
      switch id {
      // The silent helper never drew an icon. "off" has its own switch.
      case "a": ["a", "a.helper", "a.silent", "off"].map { Part(bundle: $0, binary: URL(string: "file:///A.app/\($0)-program")!) }
      case "b": [Part(bundle: "b", binary: URL(string: program)!)]
      default: []
      }
    }
    try write(a: [bundle("a.helper")], b: [binary(program)])
    launched()
    var (a, b) = (try listed("a"), try listed("b"))
    precondition(a == ["a.helper", "a"] && b == ["B App"], "a \(a) b \(b)")
    let shown = try visible()
    precondition(shown == [])
    // Nothing is rewritten while the list is complete.
    let settled = try store.read()
    try await Task.sleep(for: .seconds(2.5))
    let later = try store.read()
    precondition(later == settled)
    // macOS drops an entry when part of the app restarts.
    try write(a: [bundle("a")], b: [])
    try await Task.sleep(for: .seconds(2.5))
    (a, b) = (try listed("a"), try listed("b"))
    precondition(Set(a) == ["a", "a.helper"], "a \(a)")
    print("The switch covers every icon an app draws, including its helpers' icons")
  }),
  ("panels", {
    launched()
    delegate.changeDelay({ let item = NSMenuItem(); item.tag = 3; return item }())
    // Window 1 is always there, like a notch widget. Window 2 is the icon's own panel.
    @MainActor func windows(_ open: Set<Int>) { delegate.openPanels = { $0 == ["a"] ? open : [] } }
    windows([1])
    show("a")
    try await Task.sleep(for: .seconds(1))
    windows([1, 2])
    try await Task.sleep(for: .seconds(5))
    try verify(["a"])
    // Reaching the limit does not hide it either.
    show("b")
    show("c")
    try verify(["a", "b", "c"])
    windows([1])
    try await Task.sleep(for: .seconds(5.5))
    try verify([])
    precondition(delegate.hidden == ["a", "b", "c"])
    print("An icon stays until its own panel closes, then hides")
    let screens = [CGRect(x: 0, y: 0, width: 1280, height: 832), CGRect(x: 1280, y: -200, width: 1920, height: 1080)]
    func panel(_ layer: Int, _ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Bool {
      Panels.isPanel(layer: layer, bounds: CGRect(x: x, y: y, width: w, height: h), screens: screens)
    }
    precondition(panel(25, 682, 26, 226, 186) && panel(101, 692, -45, 196, 208))
    precondition(panel(25, 1500, -174, 300, 400))
    precondition(!panel(26, 528, 0, 224, 28))
    precondition(!panel(26, 0, 792, 40, 40) && !panel(1000, 580, 760, 120, 72))
    precondition(!panel(1000, 0, 0, 1280, 832))
    print("Menus and panels are told apart from widgets and overlays")
  }),
  ("slots", {
    launched()
    show("a")
    try verify(["a"])
    precondition(offset("a") == 441)
    show("b")
    try verify(["a", "b"])
    precondition(offset("a") == 441 && offset("b") == 442)
    show("c")
    try verify(["b", "c"])
    precondition(offset("c") == 441 && offset("b") == 442)
    print("A-ID, B-A-ID, B-C-ID slot order passed")
    try await Task.sleep(for: .seconds(4))
    show("b")
    try verify(["b", "c"])
    try await Task.sleep(for: .seconds(4))
    try verify(["b", "c"])
    try await Task.sleep(for: .seconds(4))
    try verify(["b"])
    try await Task.sleep(for: .seconds(4))
    try verify([])
    try verifyPicker(["a", "b", "c"], [])
    print("Slot limit, replacement, separate positions, renewal and staggered 10s expiry passed")
  }),
  ("pause", {
    launched()
    delegate.show("a", width: 530, edge: 440)
    delegate.show("b", width: 530, edge: 440)
    try verify(["a", "b"])
    delegate.show("a", width: 562, edge: 440)
    try verify(["a", "b"])
    try await Task.sleep(for: .seconds(8))
    let pause = NSMenuItem()
    pause.representedObject = "a"
    delegate.togglePause(pause)
    show("c")
    try verify(["a", "c"])
    // An app re-enables its icon while a is paused and c is on a timer.
    let before = try store.read()
    var changed = try AppList(before)
    precondition(changed.set(["b"], visible: true) == ["b"])
    try store.write(changed.encoded(), replacing: before)
    try await Task.sleep(for: .seconds(3))
    try verify(["a", "c"])
    print("Unexpected visibility corrected while preserving paused and timed icons")
    delegate.togglePause(pause)
    try await Task.sleep(for: .seconds(4))
    try verify(["c"])
    print("Notch capacity, paused slot protection and remaining time passed")
  }),
  ("limits", {
    launched()
    let options = delegate.dropdown().item(withTitle: "IconDrawer")!.submenu!
    let delays = options.item(withTitle: "Auto-Hide After")!.submenu!
    let limits = options.item(withTitle: "Visible Apps")!.submenu!
    precondition(delays.item(withTag: 10)?.state == .on && limits.item(withTag: 2)?.state == .on)
    delegate.changeLimit(limits.item(withTag: 3)!)
    let pause = NSMenuItem()
    pause.representedObject = "a"
    show("c")
    show("a")
    show("b")
    try verify(["a", "b", "c"])
    delegate.togglePause(pause)
    delegate.changeLimit(limits.item(withTag: 1)!)
    try verify(["a"])
    delegate.togglePause(pause)
    delegate.changeDelay(delays.item(withTag: 3)!)
    show("b")
    try verify(["b"])
    let adjusted = IconDrawer(prefs: prefs, store: store, layout: layout)
    precondition(adjusted.limit == 1 && adjusted.delay == 3)
    precondition(adjusted.summary == "1 app · 3 seconds")
    try await Task.sleep(for: .seconds(4.5))
    try verify([])
    print("Saved settings, three distinct positions, reducing to one, pause protection and 3s expiry passed")
  }),
  ("quit", {
    launched()
    show("b")
    try verify(["b"])
    precondition(delegate.applicationShouldTerminate(app) == .terminateNow)
    let restored = try AppList(delegate.store.read())
    precondition(NSArray(array: restored.rows).isEqual(to: rows))
    print("Previously hidden items and Apple controls preserved")
    // Logging out is not quitting: with Open at Login on, icons stay in the drawer.
    for reason in [kAELogOut, kAEReallyLogOut, kAERestart, kAEShutDown, kAEShowRestartDialog, kAEShowShutdownDialog] {
      precondition(IconDrawer.keepsIconsHidden(quitReason: OSType(reason), opensAtLogin: true))
      precondition(!IconDrawer.keepsIconsHidden(quitReason: OSType(reason), opensAtLogin: false))
    }
    precondition(!IconDrawer.keepsIconsHidden(quitReason: nil, opensAtLogin: true))
    precondition(!IconDrawer.keepsIconsHidden(quitReason: OSType(kAEQuitAll), opensAtLogin: true))
    print("Icons stay hidden through logout, restart and shutdown")
  }),
]
if group == "--list" {
  try? FileManager.default.removeItem(at: root)
  print(groups.map(\.name).joined(separator: "\n"))
  exit(0)
}
guard let test = groups.first(where: { $0.name == group }) else { fatalError("No test group \(group)") }
Task { @MainActor in
  var status: Int32 = 0
  do { try await test.run() } catch {
    print(error)
    status = 1
  }
  prefs.removePersistentDomain(forName: suite)
  try? FileManager.default.removeItem(at: root)
  exit(status)
}
app.run()
