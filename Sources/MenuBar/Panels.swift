import AppKit

/// Finds an app's own menu, popover or panel hanging from the menu bar.
///
/// If an icon is hidden while its popover is open, macOS 27 loses track of the popover.
/// After that happens twice to the same app, the menu bar stays visible over every
/// full-screen app until the app quits. So an icon must stay until its panel has closed.
enum Panels {
    /// Uses only window positions, which need no Screen Recording permission.
    @MainActor static func open(_ owners: Set<String>) -> Set<Int> {
        let pids = Set(NSWorkspace.shared.runningApplications.filter {
            owners.contains($0.bundleIdentifier ?? "") || owners.contains($0.executableURL?.lastPathComponent ?? "")
        }.map(\.processIdentifier))
        guard !pids.isEmpty, let primary = NSScreen.screens.first?.frame,
              let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [Record] else { return [] }
        // The window list measures down from the top of the primary display.
        let screens = NSScreen.screens.map {
            CGRect(x: $0.frame.minX, y: primary.maxY - $0.frame.maxY, width: $0.frame.width, height: $0.frame.height)
        }
        return Set(windows.compactMap { window in
            guard let pid = window[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
                  let layer = window[kCGWindowLayer as String] as? Int,
                  let bounds = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }),
                  isPanel(layer: layer, bounds: bounds, screens: screens) else { return nil }
            return window[kCGWindowNumber as String] as? Int
        })
    }

    /// Starts at the menu bar, reaches below it, floats, and is not a full-screen overlay.
    static func isPanel(layer: Int, bounds: CGRect, screens: [CGRect]) -> Bool {
        layer > 0 && screens.contains { screen in
            bounds.midX >= screen.minX && bounds.midX < screen.maxX && bounds.width < screen.width
                && bounds.minY < screen.minY + 48 && bounds.maxY > screen.minY + 60
        }
    }
}
