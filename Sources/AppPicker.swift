import SwiftUI

struct AppPicker: View {
    var apps: [(id: String, name: String, icon: NSImage)]
    @State var order: [String]
    var running: Set<String> = []
    var active: [String: Bool] = [:]
    var off: Set<String> = []
    @State private var search = ""
    let save: ([String]) -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Manage Apps").font(.headline)
            Text("Check an app to hide its icon until you need it. Uncheck it to allow it in the menu bar.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if apps.count > 8 || !search.isEmpty {
                TextField("Find an app", text: $search)
                    .textFieldStyle(.roundedBorder)
            }
            let matches = apps.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
            let checked = order.compactMap { id in matches.first { $0.id == id } }
            let outside = matches.filter { !order.contains($0.id) }
            let groups = [("Allowed in Menu Bar", outside.filter { !off.contains($0.id) }),
                          ("Off in macOS", outside.filter { off.contains($0.id) })]
            List {
                if matches.isEmpty {
                    Text(apps.isEmpty ? "No apps yet" : "No matching apps").foregroundStyle(.secondary)
                }
                if !checked.isEmpty {
                    Section("In Drawer") {
                        ForEach(checked, id: \.id) { app in
                            row(app, checked: true)
                        }
                        .onMove { offsets, destination in
                            order.move(fromOffsets: offsets, toOffset: destination)
                        }
                        .moveDisabled(!search.isEmpty)
                    }
                }
                ForEach(groups.filter { !$0.1.isEmpty }, id: \.0) { title, apps in
                    Section(title) {
                        ForEach(apps, id: \.id) { app in
                            row(app, checked: false)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .onChange(of: apps.map(\.id)) { _, ids in
                order.removeAll { !ids.contains($0) }
            }
            .frame(height: CGFloat(max(1, min(apps.count, 10))) * 34 + 64)
            Text("Missing an app? Open it once so macOS can list its icon.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider()
            HStack {
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Spacer()
                Button("Done") { save(order) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
        .frame(width: 334)
    }

    private func row(_ app: (id: String, name: String, icon: NSImage), checked: Bool) -> some View {
        HStack {
            Toggle(isOn: Binding(get: { checked }, set: { enabled in
                order.removeAll { $0 == app.id }
                if enabled { order.append(app.id) }
            })) {
                HStack(spacing: 8) {
                    Image(nsImage: app.icon).resizable().frame(width: 20, height: 20)
                    Text(app.name).lineLimit(1)
                }
            }.toggleStyle(.checkbox)
            Spacer()
            if !running.contains(app.id) {
                Text("Not running").font(.caption).foregroundStyle(.secondary)
            } else if checked, let paused = active[app.id] {
                Text(paused ? "Auto-hide paused" : "Temporary").font(.caption).foregroundStyle(.secondary)
            }
            if checked && search.isEmpty {
                Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}
