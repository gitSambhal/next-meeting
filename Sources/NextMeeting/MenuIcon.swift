import SwiftUI
import AppKit

/// A tiny calendar page with the number of meetings left drawn inside.
/// Idle is a template image, so macOS tints it for light and dark menu bars.
/// Live and soon use color.
struct CalendarGlyph: View {
    let text: String          // number inside the page; empty means a checkmark
    let state: Phase?         // nil = idle
    let countdown: String?    // shown beside the page when a meeting is soon
    var ink: Color = .black   // idle color; macOS tints the real template image, so this only matters for previews

    private var tint: Color? {
        switch state {
        case .live: return Palette.live
        case .soon: return Palette.soon
        default: return nil
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            page
            if let countdown, let tint {
                Text(countdown)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .frame(height: 15)
                    .background(Capsule().fill(tint))
            }
        }
        .padding(1)
    }

    private var page: some View {
        let ink: Color = tint == nil ? self.ink : .white
        return ZStack {
            // body
            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                .fill(tint ?? .clear)
            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                .strokeBorder(tint ?? ink, lineWidth: 1.5)
            // header band
            VStack(spacing: 0) {
                Rectangle().fill(tint == nil ? ink : Color.white.opacity(0.35)).frame(height: 4.5)
                Spacer(minLength: 0)
            }
            .clipShape(RoundedRectangle(cornerRadius: 4.5, style: .continuous))
            // content
            Group {
                if text.isEmpty {
                    Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy))
                } else {
                    Text(text).font(.system(size: 9.5, weight: .heavy, design: .rounded)).monospacedDigit()
                }
            }
            .foregroundStyle(ink)
            .offset(y: 2.2)
        }
        .frame(width: text.count > 1 ? 21 : 17, height: 16)
        .overlay(alignment: .top) {
            // binder rings
            HStack(spacing: 6) {
                Capsule().frame(width: 1.8, height: 3.5)
                Capsule().frame(width: 1.8, height: 3.5)
            }
            .foregroundStyle(tint ?? ink)
            .offset(y: -2)
        }
    }
}

/// The menu bar pill that replaces the calendar page when a meeting is ready to join.
struct JoinPill: View {
    let phase: Phase
    let countdown: String?
    var extra: Int = 0   // other meetings that you can join too

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "video.fill").font(.system(size: 10, weight: .bold))
            Text(countdown.map { "Join · \($0)" } ?? "Join")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .monospacedDigit()
            if extra > 0 {
                Text("+\(extra)")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .padding(.horizontal, 4)
                    .frame(height: 13)
                    .background(Capsule().fill(.white.opacity(0.28)))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 9)
        .frame(height: 18)
        .background(Capsule().fill(Palette.gradient(phase)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
        .padding(1)
    }
}

enum MenuIcon {
    struct Spec {
        let fingerprint: String  // same fingerprint means the same picture
        let tooltip: String
        let template: Bool
        let content: () -> AnyView
    }

    /// Decide what the icon must show. This is cheap. Drawing the picture is not, so callers
    /// compare `fingerprint` and draw only when it changed.
    @MainActor
    static func spec(store: CalendarStore) -> Spec {
        let heroSnoozed = store.hero.map { store.snoozeEnd($0) != nil } ?? false
        let state: Phase? = heroSnoozed ? nil : (store.live != nil ? .live : (store.soon != nil ? .soon : nil))

        if let m = store.joinable {
            let phase = m.phase(at: store.now)
            let cd = phase == .live ? nil : shortDuration(m.start.timeIntervalSince(store.now))
            let extra = store.joinableMeetings.count - 1
            let more = extra > 0 ? "\n\(extra) more to join after this one" : ""
            return Spec(fingerprint: "join|\(phase)|\(cd ?? "")|\(extra)",
                        tooltip: "Join \(m.title)\(more)\nRight-click for the agenda",
                        template: false,
                        content: { AnyView(JoinPill(phase: phase, countdown: cd, extra: extra)) })
        }
        let number = store.access != .granted ? "!" : (store.remaining == 0 ? "" : "\(store.remaining)")
        var cd: String? = nil
        if state == .soon, let s = store.soon { cd = shortDuration(s.start.timeIntervalSince(store.now)) }
        return Spec(fingerprint: "glyph|\(number)|\(String(describing: state))|\(cd ?? "")",
                    tooltip: store.remaining == 0 ? "No meetings with a link left today" : "\(store.remaining) meetings with a link left today",
                    template: state == nil,
                    content: { AnyView(CalendarGlyph(text: number, state: state, countdown: cd)) })
    }

    @MainActor
    static func image(for spec: Spec) -> NSImage? {
        let renderer = ImageRenderer(content: spec.content())
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        let image = renderer.nsImage
        image?.isTemplate = spec.template
        return image
    }
}
