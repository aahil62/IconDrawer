import AppKit

setbuf(stdout, nil)

let app = NSApplication.shared

// Each group runs in its own process with its own files, so build.sh can run them
// all at once. Usage: check <group>, or check --list
let group = CommandLine.arguments.dropFirst().first ?? "--list"

let suite = "IconDrawer.tests." + UUID().uuidString
let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(suite)
let prefs = UserDefaults(suiteName: suite)!
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
let store = Store(file: root.appendingPathComponent("apps.plist"))
let layout = MenuLayout(file: root.appendingPathComponent("positions.plist"))
let delegate = IconDrawer(prefs: prefs, store: store, layout: layout)
delegate.selected = ["a", "b", "c"]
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
@MainActor func verify(_ ids: Set<String>, line: Int = #line) throws {
  let state = try AppList(delegate.store.read())
  let visible = Set(state.indices.keys.filter { state.visible($0) })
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
  let eligible = list.pickerIDs(selected: delegate.selected)
  precondition(delegate.selected == inside)
  precondition(eligible == inside.union(outside))
  precondition(eligible.subtracting(delegate.selected) == outside)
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
                   "module:Sound": 219.5, MenuLayout.drawerKey: 440.0]
    let list = try AppList(store.read())
    let choices = delegate.placementMenu(targets, list: list)
    precondition(choices.item(withTitle: "Profile Switcher") != nil)
    for group in choices.items.dropFirst(2) {
        precondition(group.submenu?.items.map(\.title) == ["Left", "Right"])
    }
    let battery = choices.item(withTitle: "Battery")!.submenu!.item(withTitle: "Right")!
    delegate.setPlacement(battery)
    let saved = IconDrawer(prefs: prefs, store: store, layout: layout)
    let right = saved.placement(targets, edge: 460)
    precondition(right.offset == 220 && right.right)
    let result = MenuLayout.placing(["a", "b"], edge: right.offset!, right: right.right, in: targets)!
    let first = result["status:a::Item-0"]!
    let second = result["status:b::Item-0"]!
    precondition(220 > first && first > second && second > 219.5)
    precondition(targets.allSatisfy { result[$0.key] == $0.value })
    let missing = saved.placement([MenuLayout.drawerKey: 440], edge: 460)
    precondition(missing.offset == 440 && !missing.right)
    delegate.setPlacement(choices.item(withTitle: "Weather")!.submenu!.item(withTitle: "Left")!)
    let left = delegate.placement(targets, edge: 460)
    precondition(left.offset == 300 && !left.right)
    delegate.setPlacement(placements.items.first!)
    precondition(delegate.placement(targets, edge: 460).offset == 440)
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
    // An external off removes a selection. Auto-hide must keep its own entries.
    show("a")
    try verifyPicker(["a", "b", "c"], [])
    let enabled = try store.read()
    var external = try AppList(enabled)
    precondition(external.set(["a"], visible: false) == ["a"])
    let disabled = try external.encoded()
    try store.write(disabled, replacing: enabled)
    try await Task.sleep(for: .seconds(3))
    try verify([])
    try verifyPicker(["b", "c"], [])
    precondition(prefs.stringArray(forKey: "order") == ["b", "c"])
    precondition(IconDrawer(prefs: prefs, store: store, layout: layout).selected == ["b", "c"])
    delegate.saveSelection(["a", "b", "c"], order: ["b", "a", "c"])
    try verifyPicker(["b", "c"], [])
    try store.write(enabled, replacing: disabled)
    try verifyPicker(["b", "c"], ["a"])
    delegate.saveSelection(["a", "b", "c"], order: ["b", "c", "a"])
    try verify([])
    precondition(delegate.selected == ["a", "b", "c"])
    show("a")
    let pinned = NSMenuItem()
    pinned.representedObject = "a"
    delegate.togglePause(pinned)
    try store.write(disabled, replacing: store.read())
    _ = delegate.dropdown()
    try verifyPicker(["b", "c"], [])
    try verify([])
    try store.write(enabled, replacing: disabled)
    try verifyPicker(["b", "c"], ["a"])
    delegate.saveSelection(["a", "b", "c"], order: ["b", "c", "a"])
    show("a")
    try verify(["a"])
    print("Menu Bar Controls off, stale edits, re-enable, timed and paused removal passed")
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
