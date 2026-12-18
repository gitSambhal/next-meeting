import SwiftUI
import AppKit
import ServiceManagement

// MARK: - Design tokens

enum Palette {
    static let live = Color(red: 0.19, green: 0.82, blue: 0.35)
    static let soon = Color(red: 1.00, green: 0.62, blue: 0.04)
    static let accent = Color(red: 0.04, green: 0.52, blue: 1.00)

    static func tint(_ phase: Phase) -> Color {
        switch phase {
        case .live: return live
        case .soon: return soon
        default: return accent
        }
    }

    static func gradient(_ phase: Phase) -> LinearGradient {
        let (a, b): (Color, Color) = {
            switch phase {
            case .live: return (Color(red: 0.07, green: 0.62, blue: 0.40), Color(red: 0.19, green: 0.78, blue: 0.38))
            case .soon: return (Color(red: 0.96, green: 0.42, blue: 0.10), Color(red: 1.00, green: 0.66, blue: 0.08))
            default: return (Color(red: 0.05, green: 0.42, blue: 0.95), Color(red: 0.30, green: 0.62, blue: 1.00))
            }
        }()
        return LinearGradient(colors: [a, b], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let radius: CGFloat = 12
}

// MARK: - Popover

struct PopoverView: View {
    @EnvironmentObject var store: CalendarStore
    @State private var showPast = false
    @State private var contentHeight: CGFloat = 300

    var body: some View {
        VStack(spacing: 0) {
            HeaderView()
            switch store.access {
            case .unknown: ProgressView().controlSize(.small).frame(height: 120)
            case .denied: PermissionView()
            case .granted: list
            }
            Divider().opacity(0.4)
            FooterView()
        }
        .frame(width: 364)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.94))
    }

    @ViewBuilder private var list: some View {
        if Snapshot.active { listContent } else { scrollingList }
    }

    private var scrollingList: some View {
        ScrollView(showsIndicators: true) {
            listContent
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(max(contentHeight, 80), Self.maxHeight))
    }

    private static let maxHeight: CGFloat = 460

    private var listContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let hero = store.hero {
                HeroCard(meeting: hero, now: store.now)
            } else {
                EmptyDay(hadMeetings: !store.pastToday.isEmpty)
            }

            if !store.restToday.isEmpty {
                SectionHeader(title: "Later today", detail: nil, count: store.restToday.count)
                    .padding(.top, 4)
                ForEach(store.restToday) { MeetingRow(meeting: $0, now: store.now) }
            }

            if !store.pastToday.isEmpty { pastToggle }

            ForEach(store.futureDays, id: \.day) { group in
                SectionHeader(
                    title: dayTitle(group.day),
                    detail: Calendar.current.isDateInTomorrow(group.day)
                        ? group.day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
                        : group.day.formatted(.dateTime.day().month(.abbreviated)),
                    count: group.meetings.count
                )
                .padding(.top, 8)
                ForEach(group.meetings) { MeetingRow(meeting: $0, now: store.now, future: true) }
            }
        }
        .padding(.horizontal, Space.m)
        .padding(.bottom, Space.m)
    }

    private var pastToggle: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Button {
                withAnimation(.snappy) { showPast.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                        .rotationEffect(.degrees(showPast ? 90 : 0))
                    Text("Finished today · \(store.pastToday.count)")
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showPast {
                ForEach(store.pastToday) { MeetingRow(meeting: $0, now: store.now) }
            }
        }
        .padding(.top, Space.xs)
    }

    private func dayTitle(_ day: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInTomorrow(day) { return "Tomorrow" }
        return day.formatted(.dateTime.weekday(.wide))
    }
}

// MARK: - Header

struct HeaderView: View {
    @EnvironmentObject var store: CalendarStore

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Today")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                Text(store.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if store.access == .granted { badge }
        }
        .padding(.horizontal, Space.l)
        .padding(.top, Space.m)
        .padding(.bottom, Space.s)
    }

    @ViewBuilder private var badge: some View {
        let heroSnoozed = store.hero.map { store.snoozeEnd($0) != nil } ?? false
        let (text, tint): (String, Color) = {
            if heroSnoozed { return ("Snoozed", .secondary) }
            if store.live != nil { return ("Live now", Palette.live) }
            if store.soon != nil { return ("Starting soon", Palette.soon) }
            if store.remaining == 0 { return (store.activeToday.isEmpty ? "All done" : "No calls left", .secondary) }
            return ("\(store.remaining) left", Palette.accent)
        }()
        HStack(spacing: 6) {
            if heroSnoozed { Image(systemName: "bell.slash.fill").font(.system(size: 9)) }
            else if store.live != nil || store.soon != nil { PulseDot(color: tint) }
            Text(text).font(.system(size: 11, weight: .semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(tint.opacity(0.2)))
    }
}

struct SectionHeader: View {
    let title: String
    let detail: String?
    let count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title).font(.system(size: 12, weight: .semibold))
            if let detail { Text(detail).font(.system(size: 11)).foregroundStyle(.secondary) }
            Spacer()
            Text("\(count)")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.primary.opacity(0.1)))
        }
        .padding(.horizontal, 2)
    }
}

// MARK: - Hero card

struct HeroCard: View {
    let meeting: Meeting
    let now: Date
    @State private var expanded = Snapshot.forceExpanded
    @EnvironmentObject var store: CalendarStore

    private var phase: Phase { meeting.phase(at: now) }

    /// When the meeting is snoozed, the card goes quiet: gray, no pulse, no Join.
    private var snoozeEnd: Date? { store.snoozeEnd(meeting) }
    private var muted: Bool { snoozeEnd != nil }

    private static let mutedGradient = LinearGradient(
        colors: [Color(red: 0.36, green: 0.38, blue: 0.43), Color(red: 0.27, green: 0.29, blue: 0.34)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    private var eyebrow: String {
        if muted { return "SNOOZED" }
        switch phase {
        case .live: return "HAPPENING NOW"
        case .soon: return "STARTING SOON"
        default: return "UP NEXT"
        }
    }

    private var countdown: String {
        phase == .live
            ? "Ends in \(shortDuration(meeting.end.timeIntervalSince(now)))"
            : "Starts in \(shortDuration(meeting.start.timeIntervalSince(now)))"
    }

    /// Live: how far into the meeting. Not live: how close the start is, over the last hour.
    private var progress: Double {
        if phase == .live { return meeting.progress(at: now) }
        let window: TimeInterval = 3600
        return min(max(1 - meeting.start.timeIntervalSince(now) / window, 0), 1)
    }

    private var timeRange: String {
        let f = Date.FormatStyle.dateTime.hour().minute()
        return "\(meeting.start.formatted(f)) – \(meeting.end.formatted(f))"
    }

    var body: some View {
        VStack(spacing: 4) {
            card
            if expanded {
                DetailsView(meeting: meeting)
                    .padding(Space.m)
                    .background(DetailsBackground())
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.snappy(duration: 0.25), value: expanded)
    }

    private var card: some View {
        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: Space.s) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        if muted {
                            Image(systemName: "bell.slash.fill").font(.system(size: 8))
                        } else if phase != .upcoming {
                            PulseDot(color: .white)
                        }
                        Text(eyebrow)
                            .font(.system(size: 9, weight: .bold))
                            .tracking(0.8)
                            .opacity(0.85)
                        Text(snoozeEnd.map { "· Back at \($0.formatted(.dateTime.hour().minute()))" } ?? "· \(countdown)")
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                    }
                    Text(meeting.title)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .lineLimit(2)
                    Text(timeRange + (meeting.service.map { " · \($0)" } ?? ""))
                        .font(.system(size: 11))
                        .opacity(0.8)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if muted {
                    Button { store.unsnooze(meeting) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "bell.fill").font(.system(size: 10))
                            Text("Undo")
                        }
                    }
                    .buttonStyle(HeroJoinStyle(tint: Color(red: 0.30, green: 0.32, blue: 0.37)))
                } else if meeting.joinURL != nil {
                    joinButton()
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .opacity(0.8)
                    .rotationEffect(.degrees(expanded ? 180 : 0))
            }
            ProgressBar(value: progress, track: .white.opacity(0.25), fill: .white, animated: phase != .upcoming && !muted)
        }
        .contentShape(Rectangle())
        .onTapGesture { expanded.toggle() }
        .foregroundStyle(.white)
        .padding(.horizontal, Space.m)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: Space.radius, style: .continuous)
                .fill(muted ? Self.mutedGradient : Palette.gradient(phase))
                .shadow(color: (muted ? Color.gray : Palette.tint(phase)).opacity(0.3), radius: 6, y: 2)
        )
        .animation(.easeInOut(duration: 0.5), value: phase)
        .animation(.easeInOut(duration: 0.3), value: muted)
    }

    private func joinButton() -> some View {
        Button { joinMeeting(meeting) } label: {
            HStack(spacing: 5) {
                Image(systemName: "video.fill").font(.system(size: 10))
                Text("Join")
            }
        }
        .buttonStyle(HeroJoinStyle(tint: Palette.tint(phase)))
        .keyboardShortcut(.defaultAction)
    }
}

struct HeroJoinStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Capsule().fill(.white))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Row

struct MeetingRow: View {
    let meeting: Meeting
    let now: Date
    var future = false
    @State private var hovering = false
    @State private var expanded = Snapshot.forceExpanded && Snapshot.expandRows
    @Environment(\.colorScheme) private var scheme

    private var rowFill: Color {
        scheme == .dark
            ? Color.white.opacity(hovering ? 0.10 : 0.06)
            : Color.white.opacity(hovering ? 1.0 : 0.85)
    }

    private var phase: Phase { meeting.phase(at: now) }
    private var tint: Color { Palette.tint(phase) }

    private var startText: String { meeting.start.formatted(.dateTime.hour().minute()) }
    private var durationText: String { shortDuration(meeting.end.timeIntervalSince(meeting.start)) }

    private var status: (text: String, color: Color)? {
        switch phase {
        case .live: return ("Ends in \(shortDuration(meeting.end.timeIntervalSince(now)))", Palette.live)
        case .soon: return ("In \(shortDuration(meeting.start.timeIntervalSince(now)))", Palette.soon)
        case .upcoming where !future: return ("In \(shortDuration(meeting.start.timeIntervalSince(now)))", .secondary)
        default: return nil
        }
    }

    private var summary: some View {
        HStack(spacing: 10) {
            VStack(alignment: .trailing, spacing: 1) {
                Text(startText)
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                Text(durationText).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            }
            .frame(width: 62, alignment: .trailing)

            Capsule().fill(vivid(meeting.color)).frame(width: 4, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(meeting.title)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                HStack(spacing: 5) {
                    if let status {
                        Text(status.text).foregroundStyle(status.color).fontWeight(.semibold)
                    }
                    if let service = meeting.service {
                        if status != nil { Text("·").foregroundStyle(.secondary) }
                        Text(service).foregroundStyle(.secondary)
                    } else if status == nil {
                        Text("No video link").foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 11))
                .lineLimit(1)
            }
            Spacer(minLength: 6)

            if meeting.joinURL != nil, phase != .past {
                Button { joinMeeting(meeting) } label: {
                    Image(systemName: "video.fill")
                        .font(.system(size: 11))
                        .frame(width: 28, height: 24)
                }
                .buttonStyle(JoinStyle(tint: tint, prominent: phase == .live || phase == .soon))
                .help(meeting.service.map { "Join with \($0)" } ?? "Join")
            }

            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(expanded ? 180 : 0))
        }
        .contentShape(Rectangle())
        .onTapGesture { expanded.toggle() }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            summary
            if expanded {
                Divider().opacity(0.5).padding(.top, 8)
                DetailsView(meeting: meeting).padding(.top, 10).padding(.bottom, 3)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: Space.radius, style: .continuous)
                .fill(rowFill)
                .overlay(RoundedRectangle(cornerRadius: Space.radius, style: .continuous).strokeBorder(Color.primary.opacity(hovering ? 0.16 : 0.09), lineWidth: 1))
        )
        .opacity(phase == .past ? 0.5 : 1)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .animation(.snappy(duration: 0.25), value: expanded)
    }
}

// MARK: - Small components

struct ProgressBar: View {
    let value: Double
    let track: Color
    let fill: Color
    var animated = false
    @State private var sweep = false

    var body: some View {
        GeometryReader { g in
            let w = max(g.size.width * value, 5)
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill)
                    .frame(width: w)
                    .overlay(alignment: .leading) {
                        if animated {
                            // A soft highlight sweeps along the filled part, so the bar looks alive.
                            LinearGradient(colors: [.clear, .white.opacity(0.9), .clear], startPoint: .leading, endPoint: .trailing)
                                .frame(width: 40)
                                .offset(x: sweep ? w : -40)
                                .animation(.linear(duration: 1.6).repeatForever(autoreverses: false), value: sweep)
                        }
                    }
                    .clipShape(Capsule())
                    .shadow(color: animated ? fill.opacity(0.6) : .clear, radius: 4)
            }
        }
        .frame(height: 4)
        .animation(.easeInOut(duration: 0.6), value: value)
        .onAppear { sweep = true }
    }
}

struct JoinStyle: ButtonStyle {
    let tint: Color
    let prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(prominent ? Color.white : tint)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .background(Capsule().fill(prominent ? tint : tint.opacity(0.2)))
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

struct PulseDot: View {
    let color: Color
    @State private var on = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 6, height: 6)
            .opacity(on ? 0.3 : 1)
            .scaleEffect(on ? 0.75 : 1)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { on = true }
            }
    }
}

struct EmptyDay: View {
    let hadMeetings: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: hadMeetings ? "checkmark.circle.fill" : "sun.max.fill")
                .font(.system(size: 22))
                .foregroundStyle(hadMeetings ? Palette.live : Palette.soon)
            Text(hadMeetings ? "No more meetings today" : "No meetings today")
                .font(.system(size: 13, weight: .semibold))
            Text("Enjoy the focus time.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill((hadMeetings ? Palette.live : Palette.soon).opacity(0.08))
        )
    }
}

struct PermissionView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.fill").font(.system(size: 22)).foregroundStyle(.secondary)
            Text("Calendar access is off").font(.system(size: 13, weight: .semibold))
            Text("Allow Suhail Akhtar's Next Meeting in System Settings, Privacy & Security, Calendars.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Open Settings") {
                NSWorkspace.shared.open(URL(string:
                    "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
            }
            .buttonStyle(.borderedProminent)
            .tint(Palette.accent)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

struct FooterView: View {
    @EnvironmentObject var store: CalendarStore
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        HStack {
            Button {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
            } label: {
                Label("Open Calendar", systemImage: "calendar")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            Spacer()
            if Snapshot.active {
                // ImageRenderer cannot draw a Menu. Draw its label instead.
                Image(systemName: "ellipsis")
            } else { Menu {
                Button("Suhail Akhtar's Next Meeting \(AppInfo.versionText)") {}.disabled(true)
                Divider()
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
                if let m = store.joinable {
                    Menu("Snooze Join button") {
                        ForEach(CalendarStore.snoozeChoices, id: \.self) { n in
                            Button(n == 1 ? "1 minute" : "\(n) minutes") { store.snooze(m, minutes: n) }
                        }
                    }
                }
                Picker("Appearance", selection: $store.appearance) {
                    Text("System").tag("system")
                    Text("Light").tag("light")
                    Text("Dark").tag("dark")
                }
                Picker("Join button appears", selection: $store.joinLeadMinutes) {
                    ForEach(CalendarStore.joinLeadChoices, id: \.self) { m in
                        Text(m == 1 ? "1 minute before" : "\(m) minutes before").tag(m)
                    }
                }
                Divider()
                Button("Refresh now") { store.reload() }
                Button("Add test meeting (in 2 min)") { store.addTestMeeting() }
                Button("Remove test meetings") { store.removeTestMeetings() }
                Divider()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize() }
        }
        .font(.system(size: 11, weight: .medium))
        .padding(.horizontal, Space.l)
        .padding(.vertical, 10)
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {}
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

/// Calendar colors can be very pale. Keep the hue, raise saturation, cap brightness.
func vivid(_ color: Color) -> Color {
    guard let ns = NSColor(color).usingColorSpace(.sRGB) else { return color }
    var h: CGFloat = 0, sat: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    ns.getHue(&h, saturation: &sat, brightness: &b, alpha: &a)
    return Color(hue: Double(h), saturation: Double(max(sat, 0.65)), brightness: Double(min(max(b, 0.7), 0.9)))
}

struct DetailsBackground: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        RoundedRectangle(cornerRadius: Space.radius, style: .continuous)
            .fill(scheme == .dark ? Color.white.opacity(0.06) : Color.white.opacity(0.85))
            .overlay(RoundedRectangle(cornerRadius: Space.radius, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1))
    }
}

struct DetailsView: View {
    let meeting: Meeting
    @EnvironmentObject var store: CalendarStore

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let cal = meeting.calendarName {
                line("circle.fill", cal, tint: vivid(meeting.color), iconSize: 7)
            }
            if let org = meeting.organizer { line("person.fill", "Organizer: \(org)") }
            if let loc = meeting.location { line("mappin.and.ellipse", loc) }
            if let notes = meeting.notes { line("text.alignleft", notes, lines: 4) }
            if !meeting.guests.isEmpty { guests }
            actions
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ icon: String, _ text: String, tint: Color = .secondary, iconSize: CGFloat = 11, lines: Int = 2) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: iconSize))
                .foregroundStyle(tint)
                .frame(width: 14)
            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(.primary.opacity(0.85))
                .lineLimit(lines)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var guests: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Image(systemName: "person.2.fill").font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 14)
                Text("\(meeting.guests.count) guests")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            ForEach(meeting.guests.prefix(6)) { g in
                HStack(spacing: 8) {
                    Circle().fill(color(g.reply)).frame(width: 6, height: 6).frame(width: 14)
                    Text(g.name).font(.system(size: 11.5)).foregroundStyle(.primary.opacity(0.85)).lineLimit(1)
                    Spacer()
                    Text(label(g.reply)).font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
            if meeting.guests.count > 6 {
                Text("+\(meeting.guests.count - 6) more")
                    .font(.system(size: 10.5)).foregroundStyle(.secondary).padding(.leading, 22)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: Space.s) {
            if meeting.joinURL != nil {
                Button { joinMeeting(meeting) } label: {
                    Label("Join with \(meeting.service ?? "link")", systemImage: "video.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(WideButtonStyle(fill: Palette.accent, text: .white))
            }
            snoozeControl
            Button { openInCalendar() } label: {
                Label("Open", systemImage: "arrow.up.right.square")
                    .frame(maxWidth: meeting.joinURL == nil ? .infinity : nil)
            }
            .buttonStyle(WideButtonStyle(fill: Color.primary.opacity(0.1), text: .primary))
        }
        .padding(.top, 2)
    }

    /// Snooze hides the Join button in the menu bar for a short time.
    @ViewBuilder private var snoozeControl: some View {
        if meeting.joinURL != nil, meeting.phase(at: store.now) != .past {
            if let until = store.snoozeEnd(meeting) {
                Button { store.unsnooze(meeting) } label: {
                    Label("Snoozed until \(until.formatted(.dateTime.hour().minute()))", systemImage: "bell.slash.fill")
                }
                .buttonStyle(WideButtonStyle(fill: Palette.soon.opacity(0.22), text: Palette.soon))
                .help("Click to cancel the snooze")
            } else {
                Menu {
                    ForEach(CalendarStore.snoozeChoices, id: \.self) { m in
                        Button(m == 1 ? "1 minute" : "\(m) minutes") { store.snooze(meeting, minutes: m) }
                    }
                } label: {
                    Label("Snooze", systemImage: "bell.slash")
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(WideButtonStyle(fill: Color.primary.opacity(0.1), text: .primary))
                .fixedSize()
            }
        }
    }

    private func openInCalendar() {
        if let id = meeting.eventID, let url = URL(string: "ical://ekevent/\(id)?method=show&options=more") {
            NSWorkspace.shared.open(url)
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
        }
    }

    private func color(_ r: Guest.Reply) -> Color {
        switch r {
        case .accepted: return Palette.live
        case .tentative: return Palette.soon
        case .declined: return .red
        case .pending: return .gray
        }
    }

    private func label(_ r: Guest.Reply) -> String {
        switch r {
        case .accepted: return "Yes"
        case .tentative: return "Maybe"
        case .declined: return "No"
        case .pending: return "No reply"
        }
    }
}

struct WideButtonStyle: ButtonStyle {
    let fill: Color
    let text: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(text)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(fill))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}


enum AppInfo {
    /// For example "version 1.0.1 (2)".
    static var versionText: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "version \(v) (\(b))"
    }
}
