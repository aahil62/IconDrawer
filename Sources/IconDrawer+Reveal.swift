import AppKit

extension IconDrawer {
    var activeReveals: [String: Bool] {
        Dictionary(uniqueKeysWithValues: reveals.map { ($0.id, $0.expiry == nil) })
    }

    func pauseState(_ id: String) -> Bool? {
        reveals.first { $0.id == id }.map { $0.expiry == nil }
    }

    var delays: [Int] { [3, 5, 10, 15, 20, 30, 45, 60, 120] }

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

    func placementTargets(_ positions: [String: Double], list: AppList) -> [(key: String, name: String)] {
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
                let owner = String(key[..<split.lowerBound].dropFirst(7))
                let id = list.app(filedUnder: owner)
                // Skip leftover positions from a name macOS no longer uses for this app.
                guard list.owners(id).contains(owner),
                      id != Bundle.main.bundleIdentifier, !selected.contains(id),
                      list.indices[id] == nil || list.visible(id),
                      let name = running.first(where: { $0.bundleIdentifier == id })?.localizedName else { continue }
                targets.append((key, name))
            }
        }
        return targets.sorted { positions[$0.key]! > positions[$1.key]! }
    }

    func placement(_ positions: [String: Double], edge: Double?, list: AppList) -> (offset: Double?, right: Bool) {
        if let key = prefs.string(forKey: "placementKey"), let offset = positions[key],
           placementTargets(positions, list: list).contains(where: { $0.key == key }) {
            return (offset, prefs.bool(forKey: "placementRight"))
        }
        // macOS compares saved positions, so prefer ID's own over where it is drawn.
        let saved = list.owners("org.icondrawer.IconDrawer").compactMap { positions["status:\($0)::Drawer"] }.first
        return (saved ?? edge, false)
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

    @objc func setPlacement(_ sender: NSMenuItem) {
        // Return active icons to the drawer before changing their insertion point.
        if !reveals.isEmpty {
            guard applyHidden(selected) else { return }
            cancelReveals(except: [])
        }
        prefs.set(sender.representedObject as? String, forKey: "placementKey")
        prefs.set(sender.tag == 1, forKey: "placementRight")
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
        dropSwitchedOffReveals(list)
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
        let target = placement(positions, edge: edge, list: list)
        guard let anchor = target.offset else { alert("Couldn’t locate the ID icon on this display."); return }
        do { try layout.place(ordered, edge: anchor, right: target.right, drawer: selected,
                              owners: list.owners, original: positions) }
        catch { alert("Couldn’t save icon positions. Please retry."); return }
        // Notch width is an estimate. Never discard an app on that basis.
        let fits = MenuLayout.fits(target.right ? [] : ordered, width: width, edge: anchor, owners: list.owners,
                                   positions: positions)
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

    func cancelReveals(except retained: Set<String>) {
        reveals.removeAll { reveal in
            guard !retained.contains(reveal.id) else { return false }
            reveal.expiry?.invalidate()
            return true
        }
    }
}
