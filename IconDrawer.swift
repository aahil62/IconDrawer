import AppKit
import SwiftUI
import ServiceManagement

typealias Record = [String: Any]

struct AppList {
    var rows: [Any]
    var indices: [String: Int] = [:]

    init(_ data: Data) throws {
        let object = try PropertyListSerialization.propertyList(from: data, format: nil)
        guard let array = object as? [Any], array.count.isMultiple(of: 2) else {
            throw CocoaError(.propertyListReadCorrupt)
        }
        rows = array
        for i in stride(from: 0, to: array.count, by: 2) {
            guard let key = array[i] as? Record,
                  let bundle = key["bundle"] as? Record,
                  let id = bundle["_0"] as? String,
                  !id.hasPrefix("com.apple."), id != Bundle.main.bundleIdentifier,
                  let entry = array[i+1] as? Record, entry["isAllowed"] is Bool else { continue }
            guard indices[id] == nil else { throw CocoaError(.propertyListReadCorrupt) }
            indices[id] = i+1
        }
    }

    func visible(_ id: String) -> Bool {
        guard let i = indices[id], let row = rows[i] as? Record else { return false }
        return row["isAllowed"] as? Bool == true
    }

    func pickerIDs(selected: Set<String>) -> Set<String> {
        Set(indices.keys.filter { selected.contains($0) || visible($0) })
    }

    mutating func set(_ ids: Set<String>, visible: Bool) -> Set<String> {
        var changes = Set<String>()
        for id in ids {
            guard let i = indices[id], var row = rows[i] as? Record,
                  self.visible(id) != visible else { continue }
            row["isAllowed"] = visible
            rows[i] = row
            changes.insert(id)
        }
        return changes
    }

    func encoded() throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: rows, format: .binary, options: 0)
    }
}

struct Store {
    let file: URL
    var domain: CFString { file.deletingPathExtension().path as CFString }
    let key = "trackedApplications" as CFString

    func sync() -> Bool {
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    func read() throws -> Data {
        guard sync(), let data = CFPreferencesCopyValue(key, domain, kCFPreferencesCurrentUser,
                                                         kCFPreferencesAnyHost) as? Data else {
            throw CocoaError(.fileReadNoPermission)
        }
        return data
    }

    func write(_ data: Data, replacing original: Data) throws {
        guard try read() == original else { throw CocoaError(.fileWriteFileExists) }
        CFPreferencesSetValue(key, data as CFData, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        guard sync(), try read() == data else { throw CocoaError(.fileWriteUnknown) }
    }
}

struct MenuLayout {
    let file: URL
    private var domain: CFString { file.deletingPathExtension().path as CFString }
    private let key = "TrailingItemPreferredPositions" as CFString

    func read() -> [String: Double]? {
        guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) else { return nil }
        return CFPreferencesCopyValue(key, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String: Double]
    }

    // macOS gives us preferred offsets, not the rendered widths of other apps.
    static func fits(_ ids: [String], width: CGFloat?, edge: Double?, positions: [String: Double]?) -> Bool {
        guard let width else { return true }
        guard let edge, edge.isFinite, edge >= 0 else { return false }
        let positions = positions ?? [:]
        let count = ids.reduce(0) { total, id in
            total + max(1, positions.keys.filter { $0.hasPrefix("status:\(id)::") }.count)
        }
        return edge + 36 + Double(count) * 40 <= width
    }

    static let drawerKey = "status:org.icondrawer.IconDrawer::Drawer"

    // Positions increase toward the left. Fit every slot before the next
    // stationary item, even when macOS has assigned fractional offsets.
    static func placing(_ ids: [String], edge: Double, right: Bool = false, drawer: Set<String> = [],
                        in positions: [String: Double]) -> [String: Double]? {
        guard edge.isFinite, edge >= 0, edge < 100_000 else { return nil }
        var keys: [String] = []
        for id in ids {
            let prefix = "status:\(id)::"
            let items = positions.keys.filter { $0.hasPrefix(prefix) }.sorted { positions[$0]! < positions[$1]! }
            keys += items.isEmpty ? [prefix + "Item-0"] : items
        }
        let direction = right ? -1.0 : 1.0
        let distances = positions.filter { key, _ in
            !keys.contains(key) && !drawer.contains { key.hasPrefix("status:\($0)::") }
        }.values
            .map { ($0 - edge) * direction }.filter { $0 > 0 }
        let space = min(distances.min() ?? .infinity, right ? edge : .infinity)
        let step = min(1, space / Double(keys.count + 1))
        var result = positions
        var offset = edge
        for key in keys {
            let next = offset + step * direction
            guard next != offset, next >= 0 else { return nil }
            result[key] = next
            offset = next
        }
        return result
    }

    func place(_ ids: [String], edge: Double, right: Bool, drawer: Set<String>, original: [String: Double]) throws {
        guard let updated = Self.placing(ids, edge: edge, right: right, drawer: drawer, in: original) else { throw CocoaError(.fileNoSuchFile) }
        guard updated != original else { return }
        guard read() == original else { throw CocoaError(.fileWriteFileExists) }
        CFPreferencesSetValue(key, updated as CFDictionary, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        guard read() == updated else { throw CocoaError(.fileWriteUnknown) }
    }
}

struct AppPicker: View {
    var apps: [(id: String, name: String, icon: NSImage)]
    @State var order: [String]
    var running: Set<String> = []
    var active: [String: Bool] = [:]
    @State private var search = ""
    let save: ([String]) -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Manage Apps").font(.headline)
            Text("Check an app to hide its icon until you need it. Uncheck it to allow it in the menu bar.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if apps.count > 8 || !search.isEmpty {
                TextField("Find an app", text: $search)
                    .textFieldStyle(.roundedBorder)
            }
            let matches = apps.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
            let checked = order.compactMap { id in matches.first { $0.id == id } }
            let available = matches.filter { !order.contains($0.id) }
            List {
                if matches.isEmpty {
                    Text(apps.isEmpty ? "No apps enabled" : "No matching apps").foregroundStyle(.secondary)
                }
                if !checked.isEmpty {
                    Section("In Drawer") {
                        ForEach(checked, id: \.id) { app in
                            row(app, checked: true)
                        }
                        .onMove { offsets, destination in
                            order.move(fromOffsets: offsets, toOffset: destination)
                        }
                        .moveDisabled(!search.isEmpty)
                    }
                }
                if !available.isEmpty {
                    Section("Allowed in Menu Bar") {
                        ForEach(available, id: \.id) { app in
                            row(app, checked: false)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .onChange(of: apps.map(\.id)) { _, ids in
                order.removeAll { !ids.contains($0) }
            }
            .frame(height: CGFloat(max(1, min(apps.count, 10))) * 34 + 64)
            Text("Missing an app? Turn it on in System Settings → Menu Bar → Menu Bar Controls.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider()
            HStack {
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Spacer()
                Button("Done") { save(order) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
        .frame(width: 334)
    }

    private func row(_ app: (id: String, name: String, icon: NSImage), checked: Bool) -> some View {
        HStack {
            Toggle(isOn: Binding(get: { checked }, set: { enabled in
                order.removeAll { $0 == app.id }
                if enabled { order.append(app.id) }
            })) {
                HStack(spacing: 8) {
                    Image(nsImage: app.icon).resizable().frame(width: 20, height: 20)
                    Text(app.name).lineLimit(1)
                }
            }.toggleStyle(.checkbox)
            Spacer()
            if !running.contains(app.id) {
                Text("Not running").font(.caption).foregroundStyle(.secondary)
            } else if checked, let paused = active[app.id] {
                Text(paused ? "Auto-hide paused" : "Temporary").font(.caption).foregroundStyle(.secondary)
            }
            if checked && search.isEmpty {
                Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}

// A native menu normally ends tracking when an item is selected. A hosted button
// handles the click inside the row so the next app can be selected immediately.
struct DrawerRow: View {
    let name: String
    let icon: NSImage
    var paused: Bool?
    let select: () -> Void
    let toggle: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 4) {
            Button(action: select) {
                HStack(spacing: 7) {
                    Image(nsImage: icon).resizable().frame(width: 18, height: 18)
                    Text(name).lineLimit(1)
                    Spacer(minLength: 2)
                    if paused != nil { Image(systemName: "checkmark").font(.caption.bold()) }
                }
                .contentShape(Rectangle())
            }
            if let paused {
                Button(action: toggle) {
                    Image(systemName: paused ? "play.fill" : "pause.fill")
                        .font(.caption).frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .help(paused ? "Resume auto-hide" : "Pause auto-hide")
                .accessibilityLabel((paused ? "Resume " : "Pause ") + name)
            }
        }
        .font(.system(size: NSFont.menuFont(ofSize: 0).pointSize))
        .buttonStyle(.plain)
        .foregroundStyle(hover ? Color.white : Color.primary)
        .padding(.leading, 10).padding(.trailing, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(hover ? Color(nsColor: .selectedContentBackgroundColor) : .clear,
                    in: RoundedRectangle(cornerRadius: 7))
        .onHover { hover = $0 }
        .padding(.horizontal, 5)
    }
}

@MainActor
final class IconDrawer: NSObject, NSApplicationDelegate, NSOpenSavePanelDelegate, NSMenuDelegate {
    let store: Store
    let prefs: UserDefaults
    let layout: MenuLayout
    var selected: Set<String>
    var hidden: Set<String>

    init(prefs: UserDefaults, store: Store, layout: MenuLayout) {
        self.prefs = prefs
        self.store = store
        self.layout = layout
        selected = Set(prefs.stringArray(forKey: "selected") ?? [])
        hidden = Set(prefs.stringArray(forKey: "restore") ?? [])
        super.init()
    }

    var scoped: [URL] = []
    var requestedFile: URL?
    var picking = false
    private let picker = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .utilityWindow],
                                 backing: .buffered, defer: true)
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private struct Reveal {
        let id: String
        let slot: Int
        var expiry: Timer?
        var deadline: ContinuousClock.Instant
        var remaining: Duration = .zero
    }
    private var reveals: [Reveal] = [] {
        didSet {
            if picker.isVisible, let controller = picker.contentViewController as? NSHostingController<AppPicker> {
                controller.rootView.active = activeReveals
            }
            for row in item.menu?.items ?? [] {
                guard let id = row.representedObject as? String,
                      let view = row.view as? NSHostingView<DrawerRow> else { continue }
                view.rootView.paused = pauseState(id)
            }
        }
    }

    private var activeReveals: [String: Bool] {
        Dictionary(uniqueKeysWithValues: reveals.map { ($0.id, $0.expiry == nil) })
    }

    private func pauseState(_ id: String) -> Bool? {
        reveals.first { $0.id == id }.map { $0.expiry == nil }
    }

    private var exitTimer: Timer?
    private func watchForExit() {
        guard item.menu != nil, exitTimer == nil else { return }
        outsideTicks = 0
        let timer = Timer(timeInterval: 0.08, target: self, selector: #selector(checkPointer), userInfo: nil, repeats: true)
        exitTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private var outsideTicks = 0
    @objc private func checkPointer() {
        guard let menu = item.menu, let window = menu.items.compactMap({ $0.view?.window }).first else {
            // A vanished menu window can leave MenuBarAgent in menu tracking, which
            // keeps the bar visible over full-screen apps until the process exits.
            dismissDrawerMenu()
            return
        }
        let point = NSEvent.mouseLocation
        let inside = window.frame.insetBy(dx: -3, dy: -3).contains(point)
            || item.button?.window?.frame.contains(point) == true
            || menu.highlightedItem?.submenu != nil
        outsideTicks = inside ? 0 : outsideTicks + 1
        if outsideTicks >= 2 { dismissDrawerMenu() }
    }

    func dismissDrawerMenu() {
        exitTimer?.invalidate()
        exitTimer = nil
        guard let menu = item.menu else { return }
        menu.cancelTracking()
        if item.menu === menu { item.menu = nil }
    }

    @objc func spaceDidChange() {
        dismissDrawerMenu()
    }

    private let delays = [3, 5, 10, 15, 20, 30, 45, 60, 120]
    var delay: Int {
        let saved = prefs.integer(forKey: "hideSeconds")
        return delays.contains(saved) ? saved : 10
    }
    var limit: Int {
        let saved = prefs.integer(forKey: "appLimit")
        return saved > 0 ? saved : 2
    }
    var summary: String {
        if limit == 1 { return "1 app · \(delay) seconds" }
        return "Up to \(limit) apps · \(delay) seconds each"
    }

    static func menuBarIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 1, y: 1, width: 3, height: 14),
                         xRadius: 0.75, yRadius: 0.75).fill()
            let curve = NSBezierPath()
            curve.move(to: NSPoint(x: 6, y: 13.5))
            curve.appendArc(withCenter: NSPoint(x: 8, y: 8), radius: 5.5,
                            startAngle: 90, endAngle: -90, clockwise: true)
            curve.line(to: NSPoint(x: 6, y: 2.5))
            curve.lineWidth = 3
            curve.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Open IconDrawer"
        return image
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.autosaveName = "Drawer"
        picker.title = "IconDrawer"
        picker.isReleasedWhenClosed = false
        picker.level = .floating
        item.button?.image = Self.menuBarIcon()
        item.button?.toolTip = "IconDrawer · Right-click to edit apps"
        item.button?.target = self
        item.button?.action = #selector(click)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        for (key, file) in [("bookmark", store.file), ("layoutBookmark", layout.file)] {
            guard let data = prefs.data(forKey: key) else { continue }
            var stale = false
            if let url = try? URL(resolvingBookmarkData: data, options: [.withoutUI, .withSecurityScope],
                                  relativeTo: nil, bookmarkDataIsStale: &stale), url.path == file.path,
               url.startAccessingSecurityScopedResource() {
                scoped.append(url)
                if stale { remember(url, key: key) }
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(recover),
            name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(spaceDidChange),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        DispatchQueue.main.async { self.start() }
    }

    @objc func toggleLogin() {
        if SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        } else {
            setLogin(SMAppService.mainApp.status != .enabled)
        }
    }

    private func setLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("IconDrawer login error: %@", String(describing: error))
            alert("Couldn’t update Open at Login. Check System Settings → General → Login Items & Extensions. " + error.localizedDescription)
        }
    }

    var hasAccess: Bool { prefs.data(forKey: "bookmark") != nil }

    func start() {
        guard hasAccess else { welcome(); return }
        guard hasLayoutAccess, layout.read() != nil else {
            if !hidden.isEmpty { _ = applyHidden([], silent: true) }
            pickLayout()
            return
        }
        if visibilityTimer == nil {
            let timer = Timer(timeInterval: 2, target: self, selector: #selector(checkVisibility),
                              userInfo: nil, repeats: true)
            timer.tolerance = 0.3
            visibilityTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        recover()
        guard retry == nil else { return }
        if selected.isEmpty { editApps() }
    }

    @objc func welcome() {
        guard !picking else { return }
        let guide = NSAlert()
        guide.messageText = "Choose what stays in your menu bar"
        guide.informativeText = """
        Hide selected app icons, then use the ID icon to bring one back for ten seconds by default.

        Choose two settings files. Control Center lets IconDrawer hide and show icons. Menu Bar lets it put them to the left of ID or beside another icon you choose.

        Your choices stay on this Mac. No Accessibility or Screen Recording access.
        """
        guide.addButton(withTitle: "Choose Files…")
        guide.addButton(withTitle: "Later")
        guide.addButton(withTitle: "Quit")
        NSApp.activate(ignoringOtherApps: true)
        picking = true
        let response = guide.runModal()
        picking = false
        if response == .alertFirstButtonReturn { pick() }
        if response == .alertThirdButtonReturn { quit() }
    }

    private var retry: Task<Void, Never>?

    private var visibilityTimer: Timer?

    @objc private func checkVisibility() {
        guard retry == nil, !picking, hasAccess, hasLayoutAccess, !selected.isEmpty || picker.isVisible else { return }
        guard let list = try? AppList(store.read()) else { recover(); return }
        reconcileSelection(list)
        if picker.isVisible, let controller = picker.contentViewController as? NSHostingController<AppPicker> {
            let ids = list.pickerIDs(selected: selected)
            let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)).intersection(ids)
            if ids != pickerIDs || controller.rootView.running != running {
                pickerIDs = ids
                controller.rootView.running = running
                controller.rootView.apps = drawerApps(list) + availableApps(list, running: running)
            }
        }
        let expectedHidden = selected.subtracting(reveals.map(\.id))
        if expectedHidden.contains(where: { list.visible($0) }) { recover() }
    }

    private func reconcileSelection(_ list: AppList) {
        // Only our own hides are in the restore journal. Leave unknown entries alone.
        let disabled = selected.subtracting(hidden).filter { list.indices[$0] != nil && !list.visible($0) }
        guard !disabled.isEmpty else { return }
        selected.subtract(disabled)
        cancelReveals(except: selected)
        prefs.set(Array(selected), forKey: "selected")
        let order = prefs.stringArray(forKey: "order") ?? []
        prefs.set(order.filter { selected.contains($0) }, forKey: "order")
        item.menu?.cancelTracking()
    }

    @objc func recover() {
        retry?.cancel()
        retry = nil
        guard hasAccess, !selected.isEmpty || !hidden.isEmpty else { return }
        guard hasLayoutAccess, layout.read() != nil else {
            if !hidden.isEmpty { _ = applyHidden([], silent: true) }
            cancelReveals(except: [])
            return
        }
        if let list = try? AppList(store.read()) { reconcileSelection(list) }
        if applyHidden(selected.subtracting(reveals.map(\.id)), silent: true) {
            item.button?.toolTip = "IconDrawer · Right-click to edit apps"
            return
        }
        item.button?.toolTip = "IconDrawer · Menu bar unavailable. Retrying automatically."
        retry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
            self?.recover()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openDropdown()
        return false
    }

    private var topRight: NSPoint {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main!
        let edge = screen.auxiliaryTopRightArea?.minY ?? (screen.frame.maxY - NSStatusBar.system.thickness)
        return NSPoint(x: screen.frame.maxX - 12, y: edge - 4)
    }

    func panel(_ sender: Any, shouldEnable url: URL) -> Bool {
        url.hasDirectoryPath || url.standardizedFileURL == requestedFile?.standardizedFileURL
    }

    func requestFile(_ file: URL, key: String, message: String) -> Bool {
        guard !picking else { return false }
        picking = true
        requestedFile = file
        defer { picking = false; requestedFile = nil }
        let panel = NSOpenPanel()
        panel.delegate = self
        panel.directoryURL = file.deletingLastPathComponent()
        panel.nameFieldStringValue = file.lastPathComponent
        panel.message = message
        panel.prompt = "Allow"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url,
              url.standardizedFileURL == file.standardizedFileURL else { return false }
        guard remember(url, key: key) else {
            alert("Couldn’t save file access. Try choosing the file again.")
            return false
        }
        return true
    }

    @discardableResult
    private func remember(_ url: URL, key: String) -> Bool {
        guard let data = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) else { return false }
        prefs.set(data, forKey: key)
        return true
    }

    var hasLayoutAccess: Bool { prefs.data(forKey: "layoutBookmark") != nil }

    @objc func forgetAccess() {
        let confirm = NSAlert()
        confirm.messageText = "Restore icons and reset the drawer?"
        confirm.informativeText = "Your hidden icons will reappear. IconDrawer will clear your app list, order, timer, app limit, placement and saved file permissions, then quit. You’ll need to choose both files again next time. Icon positions and Open at Login won’t change."
        confirm.addButton(withTitle: "Cancel")
        confirm.addButton(withTitle: "Reset and Quit")
        guard confirm.runModal() == .alertSecondButtonReturn else { return }
        guard hidden.isEmpty || applyHidden([]) else { return }
        cancelReveals(except: [])
        selected.removeAll()
        for key in ["selected", "order", "bookmark", "layoutBookmark", "restore", "hideSeconds", "appLimit", "placementKey", "placementRight"] {
            prefs.removeObject(forKey: key)
        }
        quit()
    }

    @objc func pickLayout() {
        guard requestFile(layout.file, key: "layoutBookmark",
                          message: "Choose com.apple.MenuBar.plist to save icon positions. The default is left of IconDrawer. macOS keeps these positions after you quit.") else { return }
        guard layout.read() != nil else {
            prefs.removeObject(forKey: "layoutBookmark")
            alert("No saved layout found. Command-drag a menu bar icon once, then reopen ID to finish setup.")
            return
        }
        start()
    }

    private func placementTargets(_ positions: [String: Double], list: AppList) -> [(key: String, name: String)] {
        let names = ["WeatherMenu": "Weather", "FocusModes": "Focus", "AudioVideoModule": "Audio & Video",
                     "UserSwitcher": "Profile Switcher", "FastUserSwitching": "Profile Switcher",
                     "BentoBox-0": "Control Center", "WiFi": "Wi-Fi", "ScreenMirroring": "Screen Mirroring",
                     "NowPlaying": "Now Playing", "ScreenTime": "Screen Time"]
        let running = NSWorkspace.shared.runningApplications
        var targets: [(key: String, name: String)] = []
        for (key, value) in positions where value.isFinite && value >= 0 {
            if key.hasPrefix("module:") {
                let module = String(key.dropFirst(7))
                guard module != "Clock", !module.isEmpty else { continue }
                targets.append((key, names[module] ?? module))
            } else if key.hasPrefix("status:"), let split = key.range(of: "::") {
                let id = String(key[..<split.lowerBound].dropFirst(7))
                guard id != Bundle.main.bundleIdentifier, !selected.contains(id),
                      list.indices[id] == nil || list.visible(id),
                      let name = running.first(where: { $0.bundleIdentifier == id })?.localizedName else { continue }
                targets.append((key, name))
            }
        }
        return targets.sorted { positions[$0.key]! > positions[$1.key]! }
    }

    func placementMenu(_ positions: [String: Double], list: AppList) -> NSMenu {
        let menu = NSMenu()
        let targets = placementTargets(positions, list: list)
        let current = prefs.string(forKey: "placementKey")
        let right = prefs.bool(forKey: "placementRight")
        let standard = menu.addItem(withTitle: "Left of IconDrawer", action: #selector(setPlacement), keyEquivalent: "")
        standard.target = self
        if !targets.contains(where: { $0.key == current }) { standard.state = .on }
        if !targets.isEmpty { menu.addItem(.separator()) }
        var counts = [String: Int]()
        for target in targets {
            counts[target.name, default: 0] += 1
            let number = counts[target.name]!
            let title = number == 1 ? target.name : "\(target.name) (\(number))"
            let group = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
            let sides = NSMenu()
            group.submenu = sides
            if current == target.key { group.state = .on }
            for side in ["Left", "Right"] {
                let option = sides.addItem(withTitle: side, action: #selector(setPlacement), keyEquivalent: "")
                option.target = self
                option.representedObject = target.key
                option.tag = side == "Right" ? 1 : 0
                if current == target.key && right == (option.tag == 1) { option.state = .on }
            }
        }
        return menu
    }

    @objc func setPlacement(_ sender: NSMenuItem) {
        // Return active icons to the drawer before changing their insertion point.
        if !reveals.isEmpty {
            guard applyHidden(selected) else { return }
            cancelReveals(except: [])
        }
        prefs.set(sender.representedObject as? String, forKey: "placementKey")
        prefs.set(sender.tag == 1, forKey: "placementRight")
    }

    func placement(_ positions: [String: Double], edge: Double?) -> (offset: Double?, right: Bool) {
        if let key = prefs.string(forKey: "placementKey"), let offset = positions[key],
           let list = try? AppList(store.read()), placementTargets(positions, list: list).contains(where: { $0.key == key }) {
            return (offset, prefs.bool(forKey: "placementRight"))
        }
        return (positions[MenuLayout.drawerKey] ?? edge, false)
    }

    @objc func pick() {
        guard requestFile(store.file, key: "bookmark",
                          message: "Choose group.com.apple.controlcenter.plist so IconDrawer can switch selected icons on and off.") else { return }
        guard (try? AppList(store.read())) != nil else {
            alert("Couldn’t read a compatible app list. Use the ID icon to retry setup.")
            return
        }
        start()
    }

    func alert(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "IconDrawer"
        alert.informativeText = message
        alert.runModal()
    }

    @objc func click() {
        if NSApp.currentEvent?.type == .rightMouseUp || NSApp.currentEvent?.modifierFlags.contains(.control) == true {
            editApps()
        } else {
            openDropdown()
        }
    }

    func openDropdown() {
        if picking { NSApp.activate(ignoringOtherApps: true); return }
        if retry != nil { recover() }
        guard item.menu == nil, let button = item.button else { return }
        // Let AppKit anchor the menu to the status item, including on secondary displays.
        let menu = dropdown()
        menu.delegate = self
        item.menu = menu
        button.performClick(nil)
    }

    func menuDidClose(_ menu: NSMenu) {
        // Restore direct right-click access to the picker between presentations.
        if item.menu === menu {
            exitTimer?.invalidate()
            exitTimer = nil
            item.menu = nil
        }
    }

    func dropdown() -> NSMenu {
        let menu = NSMenu()
        menu.minimumWidth = 200
        menu.showsStateColumn = false
        @discardableResult
        func add(_ title: String, _ action: Selector?) -> NSMenuItem {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            entry.target = self
            return entry
        }
        if retry != nil {
            menu.addItem(.sectionHeader(title: "Menu bar unavailable · Retrying"))
            add("Retry Now", #selector(recover))
            menu.addItem(.separator())
        }
        let positions = hasLayoutAccess ? layout.read() : nil
        var placementOptions: NSMenu?
        if !hasAccess {
            add("Set Up IconDrawer…", #selector(welcome))
        } else if positions == nil {
            add("Choose Menu Bar Layout File…", #selector(pickLayout))
        } else if let list = try? AppList(store.read()), let positions {
            reconcileSelection(list)
            placementOptions = placementMenu(positions, list: list)
            let apps = drawerApps(list)
            if !apps.isEmpty {
                menu.addItem(.sectionHeader(title: summary))
                for app in apps {
                    let row = add(app.name, #selector(reveal(_:)))
                    row.representedObject = app.id
                    let content = DrawerRow(name: app.name, icon: app.icon, paused: pauseState(app.id),
                        select: { [weak self, weak row] in
                            guard let self, let row else { return }
                            self.watchForExit()
                            self.reveal(row)
                        }, toggle: { [weak self, weak row] in
                            guard let self, let row else { return }
                            self.watchForExit()
                            self.togglePause(row)
                        })
                    let view = NSHostingView(rootView: content)
                    view.frame = NSRect(x: 0, y: 0, width: 242, height: 28)
                    view.autoresizingMask = [.width]
                    row.view = view
                }
                menu.addItem(.separator())
            }
            let manageItem = add("Manage Apps…", #selector(editApps))
            manageItem.image = NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: nil)
            manageItem.preferredImageVisibility = .visible
        } else { add("Choose Menu Bar File…", #selector(pick)) }

        let options = NSMenu()
        let login = options.addItem(withTitle: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        switch SMAppService.mainApp.status {
        case .enabled: login.state = .on
        case .requiresApproval: login.title = "Approve Open at Login…"
        default: break
        }
        if hasAccess {
            func choices(_ title: String, values: [Int], current: Int, action: Selector, label: (Int) -> String) {
                let submenu = NSMenu()
                for value in values {
                    let row = submenu.addItem(withTitle: label(value), action: action, keyEquivalent: "")
                    row.target = self
                    row.tag = value
                    row.state = current == value ? .on : .off
                }
                options.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = submenu
            }
            choices("Auto-Hide After", values: delays, current: delay, action: #selector(changeDelay)) {
                "\($0) seconds"
            }
            var counts = Array(1...max(5, selected.count))
            if limit > counts.count { counts.append(limit) }
            choices("Visible Apps", values: counts, current: limit,
                    action: #selector(changeLimit)) { $0 == 1 ? "1 app" : "\($0) apps" }
            options.addItem(.separator())
            if let placementOptions {
                options.addItem(withTitle: "Placement", action: nil, keyEquivalent: "").submenu = placementOptions
            }
            options.addItem(withTitle: "Restore Icons and Reset Drawer…", action: #selector(forgetAccess), keyEquivalent: "").target = self
        }
        options.addItem(.separator())
        options.addItem(withTitle: "Quit IconDrawer", action: #selector(quit), keyEquivalent: "").target = self
        let settings = add("IconDrawer", nil)
        settings.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: nil)
        settings.preferredImageVisibility = .visible
        settings.submenu = options
        return menu
    }

    @objc func changeDelay(_ sender: NSMenuItem) {
        guard delays.contains(sender.tag) else { return }
        prefs.set(sender.tag, forKey: "hideSeconds")
    }

    @objc func changeLimit(_ sender: NSMenuItem) {
        let count = sender.tag
        guard count > 0 else { return }
        if reveals.count > count {
            let paused = reveals.filter { $0.expiry == nil }
            guard paused.count <= count else {
                alert("Resume a paused app before lowering the limit.")
                return
            }
            let recent = reveals.filter { $0.expiry != nil }.suffix(count - paused.count)
            let keep = Set(paused.map(\.id) + recent.map(\.id))
            guard applyHidden(selected.subtracting(keep)) else { return }
            cancelReveals(except: keep)
        }
        prefs.set(count, forKey: "appLimit")
    }

    @objc func reveal(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String, selected.contains(id) else { return }
        let screen = item.button?.window?.screen ?? NSScreen.main
        let edge = screen.flatMap { display -> Double? in
            guard let button = item.button, let window = button.window else { return nil }
            let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
            guard display.frame.intersects(frame), frame.width > 0 else { return nil }
            return display.frame.maxX - frame.maxX
        }
        show(id, width: screen?.auxiliaryTopRightArea?.width, edge: edge)
    }

    func show(_ id: String, width: CGFloat?, edge: Double?) {
        guard hasLayoutAccess, let positions = layout.read() else {
            alert("Choose the Menu Bar layout file from ID to place your icons.")
            return
        }
        guard let list = try? AppList(store.read()) else { recover(); return }
        reconcileSelection(list)
        guard selected.contains(id), list.indices[id] != nil else { return }
        if let index = reveals.firstIndex(where: { $0.id == id }) {
            guard reveals[index].expiry != nil else { return }
            restart(index, for: .seconds(delay))
            return
        }
        var next = reveals
        let slot: Int
        if next.count >= limit {
            guard let victim = next.firstIndex(where: { $0.expiry != nil }) else {
                alert("Resume a paused app before showing another.")
                return
            }
            slot = next.remove(at: victim).slot
        } else {
            let used = Set(next.map(\.slot))
            slot = (0...next.count).first { !used.contains($0) }!
        }
        next.append(Reveal(id: id, slot: slot, deadline: .now))
        let ordered = next.sorted { $0.slot < $1.slot }.map(\.id)
        let target = placement(positions, edge: edge)
        guard let anchor = target.offset else { alert("Couldn’t locate the ID icon on this display."); return }
        do { try layout.place(ordered, edge: anchor, right: target.right, drawer: selected, original: positions) }
        catch { alert("Couldn’t save icon positions. Please retry."); return }
        // Notch width is an estimate. Never discard an app on that basis.
        let fits = MenuLayout.fits(target.right ? [] : ordered, width: width, edge: anchor, positions: positions)
        item.button?.toolTip = fits ? "IconDrawer · Right-click to edit apps"
            : "Space is tight. Choose a placement closer to the clock."
        let visible = Set(ordered)
        guard applyHidden(selected.subtracting(visible)) else { return }
        cancelReveals(except: visible)
        reveals = next
        restart(reveals.count - 1, for: .seconds(delay))
    }

    @objc func togglePause(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let i = reveals.firstIndex(where: { $0.id == id }) else { return }
        if let task = reveals[i].expiry {
            task.invalidate()
            reveals[i].expiry = nil
            reveals[i].remaining = max(.zero, ContinuousClock.now.duration(to: reveals[i].deadline))
        } else {
            restart(i, for: reveals[i].remaining)
        }
    }

    private func restart(_ index: Int, for duration: Duration) {
        reveals[index].expiry?.invalidate()
        reveals[index].deadline = ContinuousClock.now.advanced(by: duration)
        let id = reveals[index].id
        let parts = duration.components
        let seconds = Double(parts.seconds) + Double(parts.attoseconds) / 1e18
        let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.reveals.removeAll { $0.id == id }
                self.recover()
            }
        }
        reveals[index].expiry = timer
        // Keep each deadline running while AppKit tracks the open dropdown.
        RunLoop.main.add(timer, forMode: .common)
    }

    private func cancelReveals(except retained: Set<String>) {
        reveals.removeAll { reveal in
            guard !retained.contains(reveal.id) else { return false }
            reveal.expiry?.invalidate()
            return true
        }
    }

    private func entries(_ list: AppList, ids: Set<String>) -> [(id: String, name: String, icon: NSImage)] {
        list.indices.keys.filter { ids.contains($0) }.compactMap { id -> (String, String, NSImage)? in
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
                    ?? NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.bundleURL,
                  FileManager.default.fileExists(atPath: url.path) else { return nil }
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 18, height: 18)
            return (id, url.deletingPathExtension().lastPathComponent, icon)
        }.sorted { $0.1.localizedCaseInsensitiveCompare($1.1) == .orderedAscending }
    }

    private func drawerApps(_ list: AppList) -> [(id: String, name: String, icon: NSImage)] {
        let order = prefs.stringArray(forKey: "order") ?? []
        return entries(list, ids: selected).sorted {
            (order.firstIndex(of: $0.id) ?? Int.max) < (order.firstIndex(of: $1.id) ?? Int.max)
        }
    }

    private func availableApps(_ list: AppList, running: Set<String>) -> [(id: String, name: String, icon: NSImage)] {
        let ids = list.pickerIDs(selected: selected).subtracting(selected)
        return entries(list, ids: ids.intersection(running)) + entries(list, ids: ids.subtracting(running))
    }

    func saveSelection(_ ids: Set<String>, order: [String] = []) {
        guard hasLayoutAccess, layout.read() != nil else { return }
        guard let list = try? AppList(store.read()) else { recover(); return }
        // Ignore a stale picker row if the app was switched off while editing.
        let ids = ids.filter { hidden.contains($0) || list.visible($0) }
        guard applyHidden(ids.subtracting(reveals.map(\.id))) else { return }
        cancelReveals(except: ids)
        selected = ids
        prefs.set(Array(ids), forKey: "selected")
        prefs.set(order.filter { ids.contains($0) }, forKey: "order")
        picker.close()
    }

    private var pickerIDs: Set<String> = []

    @objc func editApps() {
        guard hasAccess else { welcome(); return }
        guard hasLayoutAccess, layout.read() != nil else { pickLayout(); return }
        if picker.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            picker.makeKeyAndOrderFront(nil)
            return
        }
        guard let list = try? AppList(store.read()) else { pick(); return }
        reconcileSelection(list)
        pickerIDs = list.pickerIDs(selected: selected)
        let current = drawerApps(list)
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)).intersection(pickerIDs)
        let apps = current + availableApps(list, running: running)
        let content = NSHostingController(rootView: AppPicker(
            apps: apps, order: current.map(\.id), running: running, active: activeReveals,
            save: { self.saveSelection(Set($0), order: $0) },
            cancel: { self.picker.close() }
        ))
        picker.contentViewController = content
        picker.setContentSize(content.view.fittingSize)
        var origin = topRight
        origin.x -= picker.frame.width
        picker.setFrameTopLeftPoint(origin)
        NSApp.activate(ignoringOtherApps: true)
        picker.makeKeyAndOrderFront(nil)
    }

    func journal(_ ids: Set<String>) {
        hidden = ids
        prefs.set(Array(ids), forKey: "restore")
        prefs.synchronize()
    }

    func applyHidden(_ ids: Set<String>, silent: Bool = false) -> Bool {
        do {
            let original = try store.read()
            var list = try AppList(original)
            // Leave the recovery journal intact if macOS changes its storage format.
            guard !list.indices.isEmpty || (ids.isEmpty && hidden.isEmpty) else {
                throw CocoaError(.propertyListReadCorrupt)
            }
            let missing = hidden.union(ids).subtracting(list.indices.keys)
            guard !missing.contains(where: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }) else {
                throw CocoaError(.propertyListReadCorrupt)
            }
            let restored = list.set(hidden.subtracting(ids), visible: true)
            let added = list.set(ids, visible: false)
            let next = hidden.intersection(ids).union(added)
            if !restored.isEmpty || !added.isEmpty {
                let updated = try list.encoded()
                // Keep both sets recoverable until the single write has been verified.
                journal(hidden.union(added))
                try store.write(updated, replacing: original)
            }
            journal(next)
            return true
        } catch {
            if silent { return false }
            alert("Couldn’t confirm the change. Click the ID icon to retry. You can also restore icons in System Settings → Menu Bar → Menu Bar Controls.")
            return false
        }
    }

    @objc func quit() { NSApp.terminate(nil) }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        visibilityTimer?.invalidate()
        retry?.cancel()
        cancelReveals(except: [])
        if hasAccess && !hidden.isEmpty { _ = applyHidden([]) }
        // If access is lost, retain the journal for the next launch without blocking logout.
        return .terminateNow
    }
}
