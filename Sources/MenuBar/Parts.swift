import AppKit

/// A running piece of an app: the app itself, or a helper inside its bundle.
///
/// macOS 27 keeps one switch per app with a list of the icons it covers. When a helper draws an
/// icon, the list can end up holding only the helper. The app's own icon then ignores the switch
/// and stays in the menu bar while the switch reads Off.
struct Part {
    let bundle: String
    let binary: URL

    // Reading every running app is costly, so keep each answer until an app starts or quits.
    @MainActor private static var known: [String: [Part]] = [:]
    @MainActor private static let watcher = NSWorkspace.shared.observe(\.runningApplications) { _, _ in
        MainActor.assumeIsolated { known = [:] }
    }

    @MainActor static func running(_ id: String) -> [Part] {
        _ = watcher
        if let parts = known[id] { return parts }
        let apps = NSWorkspace.shared.runningApplications
        let home = apps.first { $0.bundleIdentifier == id }?.bundleURL?.path
        let parts = home.map { home in
            apps.compactMap { app -> Part? in
                guard let path = app.bundleURL?.path, path == home || path.hasPrefix(home + "/"),
                      let bundle = app.bundleIdentifier, let binary = app.executableURL else { return nil }
                return Part(bundle: bundle, binary: binary)
            }
        } ?? []
        known[id] = parts
        return parts
    }
}
