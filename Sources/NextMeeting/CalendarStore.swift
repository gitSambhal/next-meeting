import SwiftUI
import EventKit
import AppKit

enum Access { case unknown, granted, denied }

@MainActor
final class CalendarStore: ObservableObject {
    @Published private(set) var meetings: [Meeting] = []
    @Published private(set) var now = Date()
    @Published private(set) var access: Access = .unknown

    nonisolated(unsafe) static weak var current: CalendarStore?
    @Published private(set) var joined: Set<String> = []
    @Published private(set) var snoozedUntil: [String: Date] = [:]

    /// "system", "light" or "dark". Applies to the agenda popover.
    @Published var appearance: String = UserDefaults.standard.string(forKey: "appearance") ?? "system" {
        didSet { UserDefaults.standard.set(appearance, forKey: "appearance") }
    }

    /// How many minutes before a meeting the menu bar icon becomes a Join button.
    static let joinLeadChoices = [1, 2, 5, 10]
    @Published var joinLeadMinutes: Int = {
        let saved = UserDefaults.standard.integer(forKey: "joinLeadMinutes")
        return CalendarStore.joinLeadChoices.contains(saved) ? saved : 1
    }() {
        didSet {
            UserDefaults.standard.set(joinLeadMinutes, forKey: "joinLeadMinutes")
            scheduleTick()
        }
    }

    private let store = EKEventStore()
    private var tickTimer: Timer?
    private var reloadWork: DispatchWorkItem?
    private var lastReload = Date.distantPast
    private var lastSourceRefresh = Date.distantPast

    /// Set by the app while the agenda is open. The agenda needs smoother progress.
    var popoverVisible = false {
        didSet { if popoverVisible != oldValue { scheduleTick() } }
    }

    init(demo: [Meeting]? = nil) {
        if let demo {
            meetings = demo
            access = .granted
            return
        }
        // 1. Any change in the calendar database: a new, moved, edited or deleted meeting.
        //    Changes often come in bursts, so wait a moment and reload once.
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.requestReload() }
        }
        // 2. The Mac wakes, unlocks, or the clock, time zone or date changes.
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refreshSources(force: true); self?.requestReload() }
            }
        }
        for name in [Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange, .NSCalendarDayChanged] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.requestReload() }
            }
        }
        Task { await requestAccess() }
    }

    func requestAccess() async {
        do {
            let ok = try await store.requestFullAccessToEvents()
            access = ok ? .granted : .denied
        } catch {
            access = .denied
        }
        reload()
        scheduleTick()
    }

    /// Ask macOS to sync the calendar accounts (Google included) with their servers.
    /// macOS decides how fast new data arrives. This only asks it to check now.
    func refreshSources(force: Bool = false) {
        guard access == .granted else { return }
        if !force && Date().timeIntervalSince(lastSourceRefresh) < 120 { return }
        lastSourceRefresh = Date()
        store.refreshSourcesIfNecessary()
    }

    /// Reload soon. Many change notices in a row cause one reload.
    func requestReload() {
        reloadWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.reload() }
        reloadWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    // MARK: Adaptive clock

    /// Wake only when something can change: a state boundary, a snooze end, or the next minute step.
    /// An idle day wakes about once a minute. Near a meeting it wakes at each minute step.
    /// With the agenda open it wakes every 10 seconds, so the progress bar moves.
    private func scheduleTick() {
        tickTimer?.invalidate()
        let t = Date()
        var delay: TimeInterval = 60
        let lead = TimeInterval(joinLeadMinutes * 60)
        let busy = popoverVisible
        for m in meetings where m.end > t {
            for boundary in [m.start.addingTimeInterval(-Meeting.soonWindow), m.start.addingTimeInterval(-lead), m.start, m.end] where boundary > t {
                delay = min(delay, boundary.timeIntervalSince(t))
            }
            // Within the soon window the menu bar shows a countdown in whole minutes. Wake at each minute step.
            let untilStart = m.start.timeIntervalSince(t)
            if untilStart > 0 && untilStart <= Meeting.soonWindow {
                let toNextMinute = untilStart.truncatingRemainder(dividingBy: 60)
                delay = min(delay, toNextMinute < 0.5 ? 60 : toNextMinute)
            }
        }
        for until in snoozedUntil.values where until > t { delay = min(delay, until.timeIntervalSince(t)) }
        if busy { delay = min(delay, 10) }
        delay = max(delay, 0.5)

        let timer = Timer(timeInterval: delay + 0.05, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.onTick() }
        }
        timer.tolerance = min(delay * 0.1, 2)
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func onTick() {
        let t = Date()
        now = t
        refreshSources()
        if t.timeIntervalSince(lastReload) >= 60 { reload() }   // safety net
        scheduleTick()
    }

    func reload() {
        reloadWork?.cancel()
        lastReload = Date()
        now = lastReload
        guard access == .granted else { return }
        let cal = Calendar.current
        let start = cal.startOfDay(for: now)
        guard let end = cal.date(byAdding: .day, value: 8, to: start) else { return }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let fresh: [Meeting] = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.status != .canceled && !isDeclined($0) }
            .sorted { $0.startDate < $1.startDate }
            .map { event in
                let link = JoinLinks.find(in: event)
                return Meeting(
                    id: (event.eventIdentifier ?? UUID().uuidString) + "\(event.startDate.timeIntervalSince1970)",
                    title: (event.title?.isEmpty == false ? event.title! : "Untitled"),
                    start: event.startDate,
                    end: event.endDate,
                    color: Color(cgColor: event.calendar.cgColor ?? CGColor(gray: 0.5, alpha: 1)),
                    joinURL: link?.0,
                    service: link?.1,
                    eventID: event.eventIdentifier,
                    calendarName: event.calendar.title,
                    location: Self.plainLocation(event.location),
                    notes: TextCleaner.clean(event.notes),
                    organizer: event.organizer.flatMap { $0.isCurrentUser ? "You" : $0.name },
                    guests: (event.attendees ?? []).filter { !$0.isCurrentUser || (event.attendees?.count ?? 0) > 1 }.map {
                        Guest(name: $0.isCurrentUser ? "You" : ($0.name ?? "Guest"), reply: Self.reply($0.participantStatus))
                    },
                    myReply: event.attendees?.first(where: { $0.isCurrentUser }).map { Self.reply($0.participantStatus) },
                    created: event.creationDate
                )
            }
        // Publish only a real change. This keeps the menu bar and agenda from redrawing for nothing.
        if fresh != meetings {
            meetings = fresh
            // Forget joined and snoozed marks of meetings that no longer exist.
            let ids = Set(fresh.map { $0.id })
            joined = joined.intersection(ids)
            snoozedUntil = snoozedUntil.filter { ids.contains($0.0) }
        }
        scheduleTick()
    }

    private static func reply(_ s: EKParticipantStatus) -> Guest.Reply {
        switch s {
        case .accepted: return .accepted
        case .tentative: return .tentative
        case .declined: return .declined
        default: return .pending
        }
    }

    /// A location that is only a link is not a place. Hide it.
    private static func plainLocation(_ text: String?) -> String? {
        guard let t = text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t.lowercased().hasPrefix("http") ? nil : t
    }

    private func isDeclined(_ event: EKEvent) -> Bool {
        event.attendees?.first(where: { $0.isCurrentUser })?.participantStatus == .declined
    }

    // MARK: Derived state

    private var endOfToday: Date {
        let cal = Calendar.current
        return cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) ?? now
    }

    var today: [Meeting] { meetings.filter { $0.start < endOfToday } }
    var future: [Meeting] { meetings.filter { $0.start >= endOfToday } }

    /// Future meetings grouped by day, in date order.
    var futureDays: [(day: Date, meetings: [Meeting])] {
        let cal = Calendar.current
        let groups = Dictionary(grouping: future) { cal.startOfDay(for: $0.start) }
        return groups.keys.sorted().map { (day: $0, meetings: groups[$0]!) }
    }

    /// The live meeting, else the next one today. It gets the large card.
    var hero: Meeting? { live ?? activeToday.first }
    var restToday: [Meeting] { activeToday.filter { $0.id != hero?.id } }
    var pastToday: [Meeting] { today.filter { $0.phase(at: now) == .past } }
    var activeToday: [Meeting] { today.filter { $0.phase(at: now) != .past } }
    /// Meetings left today that have a join link. The menu bar number counts only these.
    var remaining: Int { activeToday.filter { $0.joinURL != nil }.count }
    var live: Meeting? { activeToday.first { $0.phase(at: now) == .live } }
    var soon: Meeting? { activeToday.first { $0.phase(at: now) == .soon } }

    /// A live meeting, or one that starts soon, that has a link and that you did not join yet.
    var joinable: Meeting? { joinableMeetings.first }

    /// Every meeting the Join button can open now, best first.
    /// Order: earlier start, then accepted before tentative before unanswered, then the older invite.
    var joinableMeetings: [Meeting] {
        activeToday.filter {
            $0.joinURL != nil && !joined.contains($0.id) && snoozeEnd($0) == nil
                && ($0.phase(at: now) == .live || $0.start.timeIntervalSince(now) <= TimeInterval(joinLeadMinutes * 60))
        }.sorted {
            if $0.start != $1.start { return $0.start < $1.start }
            if $0.replyRank != $1.replyRank { return $0.replyRank < $1.replyRank }
            return ($0.created ?? .distantFuture) < ($1.created ?? .distantFuture)
        }
    }

    func markJoined(_ meeting: Meeting) { joined.insert(meeting.id) }

    // MARK: Snooze

    /// Hide the Join button for one meeting for a while. It comes back when the time ends.
    func snooze(_ meeting: Meeting, minutes: Int) {
        snoozedUntil[meeting.id] = Date().addingTimeInterval(TimeInterval(minutes * 60))
        scheduleTick()
    }

    func unsnooze(_ meeting: Meeting) { snoozedUntil[meeting.id] = nil }

    /// The end time of an active snooze, or nil.
    func snoozeEnd(_ meeting: Meeting) -> Date? {
        guard let until = snoozedUntil[meeting.id], until > now else { return nil }
        return until
    }

    static let snoozeChoices = [1, 5, 10]

}

extension CalendarStore {
    static let testTitle = "Next Meeting test meeting"

    /// Add a test meeting that starts in 2 minutes with a Meet link.
    /// It goes to a local calendar when one exists, so it does not sync to Google.
    @discardableResult
    func addTestMeeting() -> String {
        guard access == .granted else { return "Calendar access is off." }
        let calendar = store.calendars(for: .event).first { $0.source.sourceType == .local && $0.allowsContentModifications }
            ?? store.defaultCalendarForNewEvents
        guard let calendar else { return "No writable calendar found." }
        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = Self.testTitle
        event.startDate = Date().addingTimeInterval(2 * 60)
        event.endDate = event.startDate.addingTimeInterval(15 * 60)
        event.notes = "Test event from Next Meeting.\nhttps://meet.google.com/abc-defg-hij"
        do {
            try store.save(event, span: .thisEvent)
            reload()
            return "Added to \(calendar.title)."
        } catch {
            return "Could not save: \(error.localizedDescription)"
        }
    }

    func removeTestMeetings() {
        guard access == .granted else { return }
        let start = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .day, value: 8, to: start)!
        let events = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
        for e in events where e.title == Self.testTitle { try? store.remove(e, span: .thisEvent) }
        reload()
    }

    /// Fake data for screenshots. Kinds: live, soon, idle.
    static func demo(_ kind: String) -> CalendarStore {
        let now = Date()
        let minsLeft = (Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!.timeIntervalSince(now)) / 60
        func m(_ title: String, _ startMin: Double, _ lenMin: Double, _ color: Color, _ svc: String?, day: Double = 0) -> Meeting {
            let start = now.addingTimeInterval(startMin * 60 + day * 86400)
            return Meeting(id: UUID().uuidString, title: title, start: start,
                           end: start.addingTimeInterval(lenMin * 60), color: color,
                           joinURL: svc == nil ? nil : URL(string: "https://example.com"), service: svc)
        }
        let blue = Color(red: 0.04, green: 0.52, blue: 1), teal = Color(red: 0.2, green: 0.8, blue: 0.8)
        let pink = Color(red: 1, green: 0.3, blue: 0.5), violet = Color(red: 0.6, green: 0.4, blue: 1)
        var list: [Meeting] = []
        switch kind {
        case "live", "snoozed": list.append(m("Sprint planning", -20, 60, blue, "Meet"))
        case "soon": list.append(m("Design review", 8, 45, violet, "Zoom"))
        case "join": list.append(m("Design review", 0.9, 45, violet, "Zoom"))
        default: list.append(m("Design review", min(95, minsLeft * 0.3), 45, violet, "Zoom"))
        }
        list += [
            m("1:1 with Priya", min(150, minsLeft * 0.55), 30, teal, "Meet"),
            m("Quarterly offsite prep", min(300, minsLeft * 0.75), 40, pink, nil),
            m("POS Team", 24 * 60 - 600, 45, teal, "Meet"),
            m("Busy", 24 * 60 - 400, 60, blue, nil),
            m("Integration sync", 48 * 60 - 700, 30, violet, "Teams"),
        ]
        list[0].calendarName = "Work"
        list[0].organizer = "Priya Nair"
        list[0].location = "Room 4B, Singapore office"
        list[0].notes = "Review the Q1 roadmap and agree on scope. Bring open questions about the POS rollout."
        list[0].guests = [Guest(name: "You", reply: .accepted), Guest(name: "Priya Nair", reply: .accepted),
                          Guest(name: "Omar Haddad", reply: .tentative), Guest(name: "Lena Fischer", reply: .pending),
                          Guest(name: "Kenji Mori", reply: .declined)]
        let store = CalendarStore(demo: list)
        if kind == "snoozed" { store.snooze(list[0], minutes: 5) }
        return store
    }
}
