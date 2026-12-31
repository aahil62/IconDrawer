import AppKit
import ServiceManagement

extension IconDrawer {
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
    func remember(_ url: URL, key: String) -> Bool {
        guard let data = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil) else { return false }
        prefs.set(data, forKey: key)
        return true
    }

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
}
