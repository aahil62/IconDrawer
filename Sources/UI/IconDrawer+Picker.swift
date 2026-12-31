import AppKit
import SwiftUI

extension IconDrawer {
    private var topRight: NSPoint {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main!
        let edge = screen.auxiliaryTopRightArea?.minY ?? (screen.frame.maxY - NSStatusBar.system.thickness)
        return NSPoint(x: screen.frame.maxX - 12, y: edge - 4)
    }

    func entries(_ list: AppList, ids: Set<String>) -> [(id: String, name: String, icon: NSImage)] {
        list.indices.keys.filter { ids.contains($0) }.compactMap { id -> (String, String, NSImage)? in
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
                    ?? NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.bundleURL,
                  FileManager.default.fileExists(atPath: url.path) else { return nil }
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 18, height: 18)
            return (id, url.deletingPathExtension().lastPathComponent, icon)
        }.sorted { $0.1.localizedCaseInsensitiveCompare($1.1) == .orderedAscending }
    }

    func drawerApps(_ list: AppList) -> [(id: String, name: String, icon: NSImage)] {
        let order = prefs.stringArray(forKey: "order") ?? []
        return entries(list, ids: selected).sorted {
            (order.firstIndex(of: $0.id) ?? Int.max) < (order.firstIndex(of: $1.id) ?? Int.max)
        }
    }

    func availableApps(_ list: AppList, running: Set<String>) -> [(id: String, name: String, icon: NSImage)] {
        let ids = Set(list.indices.keys).subtracting(selected)
        return entries(list, ids: ids.intersection(running)) + entries(list, ids: ids.subtracting(running))
    }

    /// Apps outside the drawer that are off in macOS.
    func switchedOff(_ list: AppList) -> Set<String> {
        Set(list.indices.keys.filter { !selected.contains($0) && !list.visible($0) })
    }

    func saveSelection(_ ids: Set<String>, order: [String] = []) {
        guard hasLayoutAccess, layout.read() != nil else { return }
        guard let list = try? AppList(store.read()) else { recover(); return }
        // Ignore a stale picker row if macOS dropped the app while editing.
        let ids = ids.filter { hidden.contains($0) || list.indices[$0] != nil }
        guard applyHidden(ids.subtracting(reveals.map(\.id))) else { return }
        cancelReveals(except: ids)
        selected = ids
        prefs.set(Array(ids), forKey: "selected")
        prefs.set(order.filter { ids.contains($0) }, forKey: "order")
        picker.close()
    }

    @objc func editApps() {
        guard hasAccess else { welcome(); return }
        guard hasLayoutAccess, layout.read() != nil else { pickLayout(); return }
        if picker.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            picker.makeKeyAndOrderFront(nil)
            return
        }
        guard let list = try? AppList(store.read()) else { pick(); return }
        dropSwitchedOffReveals(list)
        pickerIDs = Set(list.indices.keys)
        let current = drawerApps(list)
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)).intersection(pickerIDs)
        let apps = current + availableApps(list, running: running)
        let content = NSHostingController(rootView: AppPicker(
            apps: apps, order: current.map(\.id), running: running, active: activeReveals, off: switchedOff(list),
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
}
