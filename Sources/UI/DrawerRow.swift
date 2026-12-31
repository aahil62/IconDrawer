import SwiftUI

// A native menu normally ends tracking when an item is selected. A hosted button
// handles the click inside the row so the next app can be selected immediately.
struct DrawerRow: View {
    let name: String
    let icon: NSImage
    var running = true
    var paused: Bool?
    let select: () -> Void
    let toggle: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 4) {
            Button(action: select) {
                HStack(spacing: 7) {
                    Image(nsImage: icon).resizable().frame(width: 18, height: 18)
                    Text(name).lineLimit(1)
                    Spacer(minLength: 2)
                    if !running { Text("Not running").font(.caption).opacity(0.6) }
                    if paused != nil { Image(systemName: "checkmark").font(.caption.bold()) }
                }
                .contentShape(Rectangle())
            }
            if let paused {
                Button(action: toggle) {
                    Image(systemName: paused ? "play.fill" : "pause.fill")
                        .font(.caption).frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .help(paused ? "Resume auto-hide" : "Pause auto-hide")
                .accessibilityLabel((paused ? "Resume " : "Pause ") + name)
            }
        }
        .font(.system(size: NSFont.menuFont(ofSize: 0).pointSize))
        .buttonStyle(.plain)
        .foregroundStyle(hover ? Color.white : Color.primary)
        .padding(.leading, 10).padding(.trailing, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(hover ? Color(nsColor: .selectedContentBackgroundColor) : .clear,
                    in: RoundedRectangle(cornerRadius: 7))
        .onHover { hover = $0 }
        .padding(.horizontal, 5)
    }
}
