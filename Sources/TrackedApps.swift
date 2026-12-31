import Foundation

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
