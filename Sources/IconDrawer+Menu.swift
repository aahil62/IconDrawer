import AppKit
import ServiceManagement
import SwiftUI

extension IconDrawer {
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

    private func watchForExit() {
        guard item.menu != nil, exitTimer == nil else { return }
        outsideTicks = 0
        let timer = Timer(timeInterval: 0.08, target: self, selector: #selector(checkPointer), userInfo: nil, repeats: true)
        exitTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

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
            dropSwitchedOffReveals(list)
            placementOptions = placementMenu(positions, list: list)
            let apps = drawerApps(list)
            if !apps.isEmpty {
                let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
                menu.addItem(.sectionHeader(title: summary))
                for app in apps {
                    let row = add(app.name, #selector(reveal(_:)))
                    row.representedObject = app.id
                    let content = DrawerRow(name: app.name, icon: app.icon, running: running.contains(app.id), paused: pauseState(app.id),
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
}
