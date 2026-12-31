import AppKit
import ServiceManagement
import SwiftUI

@MainActor
final class IconDrawer: NSObject, NSApplicationDelegate, NSOpenSavePanelDelegate, NSMenuDelegate {
    let store: Store
    let prefs: UserDefaults
    let layout: MenuLayout
    var selected: Set<String>

    var hidden: Set<String>
    /// The panels each revealed app already had on screen before its icon came back.
    private var ownPanels: [String: Set<Int>] = [:]
    var openPanels: @MainActor (Set<String>) -> Set<Int> = Panels.open
    var runningParts: @MainActor (String) -> [Part] = Part.running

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

    let picker = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .utilityWindow],
                                 backing: .buffered, defer: true)

    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    struct Reveal {
        let id: String
        let slot: Int
        var expiry: Timer?
        var deadline: ContinuousClock.Instant
        var remaining: Duration = .zero
    }

    var reveals: [Reveal] = [] {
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

    var exitTimer: Timer?
    var outsideTicks = 0
    var retry: Task<Void, Never>?
    private var visibilityTimer: Timer?
    var pickerIDs: Set<String> = []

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

    @objc private func checkVisibility() {
        guard retry == nil, !picking, hasAccess, hasLayoutAccess, !selected.isEmpty || picker.isVisible else { return }
        guard let list = try? AppList(store.read()) else { recover(); return }
        dropSwitchedOffReveals(list)
        if picker.isVisible, let controller = picker.contentViewController as? NSHostingController<AppPicker> {
            let ids = Set(list.indices.keys)
            let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)).intersection(ids)
            if controller.rootView.off != switchedOff(list) { controller.rootView.off = switchedOff(list) }
            if ids != pickerIDs || controller.rootView.running != running {
                pickerIDs = ids
                controller.rootView.running = running
                controller.rootView.apps = drawerApps(list) + availableApps(list, running: running)
            }
        }
        let expectedHidden = selected.subtracting(reveals.map(\.id))
        if expectedHidden.contains(where: { list.indices[$0] != nil && (list.visible($0) || !hidden.contains($0)) })
            || !uncoveredIcons(expectedHidden, list).isEmpty { recover() }
    }

    /// Icons that would stay in the menu bar because macOS left them off their app's switch.
    private func uncoveredIcons(_ ids: Set<String>, _ list: AppList) -> [String: [Record]] {
        guard let positions = layout.read() else { return [:] }
        var result: [String: [Record]] = [:]
        for id in ids where list.indices[id] != nil {
            let locations = list.uncovered(id, parts: runningParts(id), positions: positions)
            if !locations.isEmpty { result[id] = locations }
        }
        return result
    }

    /// An app in the drawer belongs to IconDrawer, whichever way macOS switches it. If macOS turned
    /// a revealed icon off, it is simply back in the drawer.
    func dropSwitchedOffReveals(_ list: AppList) {
        let off = reveals.map(\.id).filter { !list.visible($0) }
        guard !off.isEmpty else { return }
        journal(hidden.union(off))
        cancelReveals(except: Set(reveals.map(\.id)).subtracting(off))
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
        if let list = try? AppList(store.read()) { dropSwitchedOffReveals(list) }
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

    var hasLayoutAccess: Bool { prefs.data(forKey: "layoutBookmark") != nil }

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
            // Hiding an icon while its panel is open leaves the menu bar stuck over full-screen
            // apps. Leave it for now. checkVisibility hides it once the panel has closed.
            let busy = ids.filter { id in
                guard list.visible(id), let before = ownPanels[id] else { return false }
                return !openPanels(Set([id] + list.owners(id))).isSubset(of: before)
            }
            let hiding = ids.subtracting(busy)
            let uncovered = uncoveredIcons(hiding, list)
            for (id, locations) in uncovered { list.cover(id, locations) }
            let restored = list.set(hidden.subtracting(ids), visible: true)
            let added = list.set(hiding, visible: false)
            // Everything in the drawer is ours to restore, including apps that were already off.
            let next = hiding.filter { list.indices[$0] != nil || hidden.contains($0) }
            for id in added { ownPanels[id] = nil }
            for id in restored { ownPanels[id] = openPanels(Set([id] + list.owners(id))) }
            if !restored.isEmpty || !added.isEmpty || !uncovered.isEmpty {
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


    /// Logging out is not quitting. Icons stay in the drawer if IconDrawer will be back at login.
    static func keepsIconsHidden(quitReason: OSType?, opensAtLogin: Bool) -> Bool {
        let ending = [kAELogOut, kAEReallyLogOut, kAERestart, kAEShutDown, kAEShowRestartDialog, kAEShowShutdownDialog]
        return opensAtLogin && ending.contains { quitReason == OSType($0) }
    }

    private var quitReason: OSType? {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let reason = AEKeyword(kAEQuitReason)
        return (event?.attributeDescriptor(forKeyword: reason) ?? event?.paramDescriptor(forKeyword: reason))?.enumCodeValue
    }

    @objc func quit() { NSApp.terminate(nil) }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        visibilityTimer?.invalidate()
        retry?.cancel()
        cancelReveals(except: [])
        let staying = Self.keepsIconsHidden(quitReason: quitReason, opensAtLogin: SMAppService.mainApp.status == .enabled)
        if staying { _ = applyHidden(selected, silent: true) }
        else if hasAccess && !hidden.isEmpty { _ = applyHidden([]) }
        // If access is lost, retain the journal for the next launch without blocking logout.
        return .terminateNow
    }
}
