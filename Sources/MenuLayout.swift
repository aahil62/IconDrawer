import Foundation

struct MenuLayout {
    let file: URL
    private var domain: CFString { file.deletingPathExtension().path as CFString }
    private let key = "TrailingItemPreferredPositions" as CFString

    func read() -> [String: Double]? {
        guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) else { return nil }
        return CFPreferencesCopyValue(key, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String: Double]
    }

    // macOS gives us preferred offsets, not the rendered widths of other apps.
    static func fits(_ ids: [String], width: CGFloat?, edge: Double?, owners: (String) -> [String] = { [$0] },
                     positions: [String: Double]?) -> Bool {
        guard let width else { return true }
        guard let edge, edge.isFinite, edge >= 0 else { return false }
        let positions = positions ?? [:]
        let count = ids.reduce(0) { total, id in
            total + max(1, keys(owners(id), in: positions).count)
        }
        return edge + 36 + Double(count) * 40 <= width
    }

    static func keys(_ owners: [String], in positions: [String: Double]) -> [String] {
        positions.keys.filter { key in owners.contains { key.hasPrefix("status:\($0)::") } }
    }

    // Positions increase toward the left. Fit every slot before the next
    // stationary item, even when macOS has assigned fractional offsets.
    static func placing(_ ids: [String], edge: Double, right: Bool = false, drawer: Set<String> = [],
                        owners: (String) -> [String] = { [$0] },
                        in positions: [String: Double]) -> [String: Double]? {
        guard edge.isFinite, edge >= 0, edge < 100_000 else { return nil }
        var keys: [String] = []
        for id in ids {
            let items = Self.keys(owners(id), in: positions).sorted { positions[$0]! < positions[$1]! }
            keys += items.isEmpty ? ["status:\(owners(id)[0])::Item-0"] : items
        }
        let direction = right ? -1.0 : 1.0
        let movable = Set(keys + Self.keys(drawer.flatMap(owners), in: positions))
        let distances = positions.filter { key, _ in !movable.contains(key) }.values
            .map { ($0 - edge) * direction }.filter { $0 > 0 }
        let space = min(distances.min() ?? .infinity, right ? edge : .infinity)
        let step = min(1, space / Double(keys.count + 1))
        var result = positions
        var offset = edge
        for key in keys {
            let next = offset + step * direction
            guard next != offset, next >= 0 else { return nil }
            result[key] = next
            offset = next
        }
        return result
    }

    func place(_ ids: [String], edge: Double, right: Bool, drawer: Set<String>, owners: (String) -> [String],
               original: [String: Double]) throws {
        guard let updated = Self.placing(ids, edge: edge, right: right, drawer: drawer, owners: owners, in: original) else { throw CocoaError(.fileNoSuchFile) }
        guard updated != original else { return }
        guard read() == original else { throw CocoaError(.fileWriteFileExists) }
        CFPreferencesSetValue(key, updated as CFDictionary, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        guard read() == updated else { throw CocoaError(.fileWriteUnknown) }
    }
}
