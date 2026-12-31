import AppKit
import SwiftUI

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

    func reconcileSelection(_ list: AppList) {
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
