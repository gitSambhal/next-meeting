import SwiftUI
import EventKit

enum Phase { case past, live, soon, upcoming }

struct Guest: Equatable, Identifiable {
    enum Reply { case accepted, tentative, declined, pending }
    let id = UUID()
    let name: String
    let reply: Reply

    /// The id is random per object. Ignore it, so a reload of unchanged data compares equal.
    static func == (a: Guest, b: Guest) -> Bool { a.name == b.name && a.reply == b.reply }
}

struct Meeting: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let color: Color
    let joinURL: URL?
    let service: String?
    var eventID: String? = nil
    var calendarName: String? = nil
    var location: String? = nil
    var notes: String? = nil
    var organizer: String? = nil
    var guests: [Guest] = []
    /// Your own reply. Nil when the meeting has no guests (your own event).
    var myReply: Guest.Reply? = nil
    /// When the event was created in the calendar. An earlier date means the invite came first.
    var created: Date? = nil

    /// Lower comes first. Accepted meetings come before tentative ones, and those before unanswered ones.
    var replyRank: Int {
        switch myReply {
        case nil, .accepted?: return 0
        case .tentative?: return 1
        default: return 2
        }
    }

    static let soonWindow: TimeInterval = 15 * 60

    func phase(at now: Date) -> Phase {
        if now >= end { return .past }
        if now >= start { return .live }
        if start.timeIntervalSince(now) <= Self.soonWindow { return .soon }
        return .upcoming
    }

    func progress(at now: Date) -> Double {
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return 0 }
        return min(max(now.timeIntervalSince(start) / total, 0), 1)
    }
}

func shortDuration(_ seconds: TimeInterval) -> String {
    let minutes = max(Int((seconds / 60).rounded(.up)), 1)
    if minutes < 60 { return "\(minutes)m" }
    let h = minutes / 60, m = minutes % 60
    return m == 0 ? "\(h)h" : "\(h)h \(m)m"
}

enum JoinLinks {
    private static let services: [(host: String, name: String)] = [
        ("meet.google.com", "Meet"),
        ("zoom.us", "Zoom"),
        ("teams.microsoft.com", "Teams"),
        ("teams.live.com", "Teams"),
        ("webex.com", "Webex"),
        ("whereby.com", "Whereby"),
        ("gotomeeting.com", "GoTo"),
        ("chime.aws", "Chime"),
        ("bluejeans.com", "BlueJeans"),
        ("around.co", "Around"),
        ("huddle.team", "Huddle"),
    ]
    private static let urlPattern = try! NSRegularExpression(pattern: #"https?://[^\s<>"')\]]+"#)

    static func find(in event: EKEvent) -> (URL, String)? {
        var sources: [String] = []
        if let u = event.url { sources.append(u.absoluteString) }
        if let l = event.location { sources.append(l) }
        if let n = event.notes { sources.append(n) }
        for text in sources {
            let range = NSRange(text.startIndex..., in: text)
            for match in urlPattern.matches(in: text, range: range) {
                guard let r = Range(match.range, in: text) else { continue }
                var raw = String(text[r])
                while let last = raw.last, ".,;:".contains(last) { raw.removeLast() }
                guard let url = URL(string: raw), let host = url.host?.lowercased() else { continue }
                if let s = services.first(where: { host == $0.host || host.hasSuffix("." + $0.host) }) {
                    return (url, s.name)
                }
            }
        }
        return nil
    }
}

enum TextCleaner {
    private static let url = try! NSRegularExpression(pattern: #"https?://\S+"#)
    private static let tags = try! NSRegularExpression(pattern: #"<[^>]+>"#)

    /// Remove links and HTML so a short plain description is left.
    static func clean(_ text: String?) -> String? {
        guard var t = text else { return nil }
        for re in [tags, url] {
            t = re.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: " ")
        }
        t = t.replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&amp;", with: "&")
        let lines = t.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { line in
                let l = line.lowercased()
                return line.count > 2 && !l.hasPrefix("join with") && !l.contains("invitation from google")
                    && !l.contains("to stop receiving") && !l.contains("forwarding this invitation")
                    && !l.hasPrefix("meeting id") && !l.hasPrefix("passcode") && !l.hasPrefix("join by phone")
            }
        let joined = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : String(joined.prefix(400))
    }
}
