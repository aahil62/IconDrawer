import Foundation

typealias Record = [String: Any]

struct AppList {
    var rows: [Any]
    var indices: [String: Int] = [:]
    private var filed: [String: [String]] = [:]

    init(_ data: Data) throws {
        let object = try PropertyListSerialization.propertyList(from: data, format: nil)
        guard let array = object as? [Any], array.count.isMultiple(of: 2) else {
            throw CocoaError(.propertyListReadCorrupt)
        }
        rows = array
        for i in stride(from: 0, to: array.count, by: 2) {
            guard let key = array[i] as? Record,
                  let bundle = key["bundle"] as? Record,
                  let id = bundle["_0"] as? String, !id.hasPrefix("com.apple."),
                  let entry = array[i+1] as? Record, entry["isAllowed"] is Bool else { continue }
            filed[id] = (entry["menuItemLocations"] as? [Record])?.compactMap(Self.owner)
            guard id != Bundle.main.bundleIdentifier else { continue }
            guard indices[id] == nil else { throw CocoaError(.propertyListReadCorrupt) }
            indices[id] = i+1
        }
    }

    /// The names macOS files an app's icon positions under. Usually its bundle identifier, but
    /// it can be a helper's, and for an ad hoc signed app it is the executable's name.
    func owners(_ id: String) -> [String] {
        guard let owners = filed[id], !owners.isEmpty else { return [id] }
        return owners
    }

    /// The app whose icon macOS files under this name.
    func app(filedUnder owner: String) -> String {
        filed.first { $0.value.contains(owner) }?.key ?? owner
    }

    /// Icons an app has drawn that its switch does not cover, in the form macOS files them.
    func uncovered(_ id: String, parts: [Part], positions: [String: Double]) -> [Record] {
        let listed = owners(id)
        return parts.filter { $0.bundle == id || indices[$0.bundle] == nil }.flatMap { part -> [Record] in
            let forms: [(name: String, location: Record)] = [
                (part.bundle, ["bundle": ["_0": part.bundle]]),
                (part.binary.lastPathComponent, ["adhocBinary": ["_0": ["relative": part.binary.absoluteString]]]),
            ]
            return forms.filter { form in
                !listed.contains(form.name) && !MenuLayout.keys([form.name], in: positions).isEmpty
            }.map(\.location)
        }
    }

    mutating func cover(_ id: String, _ locations: [Record]) {
        guard let i = indices[id], var row = rows[i] as? Record else { return }
        let all = (row["menuItemLocations"] as? [Record] ?? []) + locations
        row["menuItemLocations"] = all
        rows[i] = row
        filed[id] = all.compactMap(Self.owner)
    }

    private static func owner(_ location: Record) -> String? {
        if let bundle = location["bundle"] as? Record { return bundle["_0"] as? String }
        let binary = (location["adhocBinary"] as? Record)?["_0"] as? Record
        return (binary?["relative"] as? String).flatMap { URL(string: $0)?.lastPathComponent }
    }

    func visible(_ id: String) -> Bool {
        guard let i = indices[id], let row = rows[i] as? Record else { return false }
        return row["isAllowed"] as? Bool == true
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
