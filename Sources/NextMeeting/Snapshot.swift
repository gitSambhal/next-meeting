import SwiftUI
import AppKit

/// Offscreen renders of the real views, used for the website images.
/// Usage: NextMeeting --snapshot <kind> <output-dir> where kind is idle, soon, join, live, or live-hero.
enum Snapshot {
    nonisolated(unsafe) static var forceExpanded = false
    nonisolated(unsafe) static var expandRows = true
    nonisolated(unsafe) static var active = false

    @MainActor
    static func render(kind: String, path: String) {
        active = true
        for (scheme, name) in [(ColorScheme.dark, "dark"), (.light, "light")] {
            NSApplication.shared.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            forceExpanded = kind.hasSuffix("-hero")
            expandRows = false
            let store = CalendarStore.demo(kind.replacingOccurrences(of: "-hero", with: ""))
            let view = PopoverView()
                .environmentObject(store)
                .background(Color(nsColor: scheme == .dark ? NSColor(white: 0.13, alpha: 1) : NSColor(white: 0.965, alpha: 1)))
                .environment(\.colorScheme, scheme)
            write(view, scale: 2, to: "\(path)/pop-\(kind)-\(name).png")
        }

        // Menu bar icons, transparent background.
        func icon(_ name: String, _ text: String, _ st: Phase?, _ cd: String?, ink: Color = .black) {
            write(CalendarGlyph(text: text, state: st, countdown: cd, ink: ink).padding(2), scale: 8, to: "\(path)/icon-\(name).png")
        }
        icon("idle-dark", "2", nil, nil, ink: .white)
        icon("idle-light", "2", nil, nil, ink: .black)
        icon("soon", "2", .soon, "8m")
        icon("joined", "2", .live, nil)
        write(JoinPill(phase: .soon, countdown: "1m").padding(2), scale: 8, to: "\(path)/icon-join-soon.png")
        write(JoinPill(phase: .live, countdown: nil).padding(2), scale: 8, to: "\(path)/icon-join-live.png")
        write(JoinPill(phase: .live, countdown: nil, extra: 1).padding(2), scale: 8, to: "\(path)/icon-join-more.png")
    }

    @MainActor
    private static func write<V: View>(_ view: V, scale: CGFloat, to file: String) {
        let r = ImageRenderer(content: view)
        r.scale = scale
        if let img = r.nsImage, let tiff = img.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: file))
        }
    }
}
