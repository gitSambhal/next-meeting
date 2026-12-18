import SwiftUI
import AppKit
import Combine

@main
struct NextMeetingApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--banner"), args.count > i + 2 {
            AppIconRenderer.renderBanner(assets: args[i + 1], to: args[i + 2])
            exit(0)
        }
        if let i = args.firstIndex(of: "--icon"), args.count > i + 1 {
            AppIconRenderer.render(to: args[i + 1])
            exit(0)
        }
        if let i = args.firstIndex(of: "--snapshot"), args.count > i + 2 {
            Snapshot.render(kind: args[i + 1], path: args[i + 2])
            exit(0)
        }
    }

    var body: some Scene {
        Settings { EmptyView() }
    }
}

/// Owns the menu bar item. A plain click joins the meeting when one is ready.
/// Otherwise a click opens the agenda. Right-click, Control-click or Option-click always open the agenda.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let store = CalendarStore()
    private var item: NSStatusItem!
    private let popover = NSPopover()
    private var bag = Set<AnyCancellable>()
    private var outsideClickMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        CalendarStore.current = store

        let host = NSHostingController(rootView: PopoverView().environmentObject(store))
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        store.$appearance
            .receive(on: DispatchQueue.main)
            .sink { [weak self] value in
                switch value {
                case "light": self?.popover.appearance = NSAppearance(named: .aqua)
                case "dark": self?.popover.appearance = NSAppearance(named: .darkAqua)
                default: self?.popover.appearance = nil
                }
            }
            .store(in: &bag)

        // objectWillChange fires before the value changes. Waiting a moment also joins bursts of changes.
        store.objectWillChange
            .debounce(for: .milliseconds(40), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshIcon() }
            .store(in: &bag)
        refreshIcon()
    }

    private var lastIconFingerprint = ""

    /// Draw the icon only when what it shows has changed.
    private func refreshIcon() {
        guard let button = item.button else { return }
        let spec = MenuIcon.spec(store: store)
        guard spec.fingerprint != lastIconFingerprint else { return }
        lastIconFingerprint = spec.fingerprint
        button.image = MenuIcon.image(for: spec)
        button.toolTip = spec.tooltip
    }

    // The built-in transient behavior stops working after the ⋯ menu opens and closes.
    // A global monitor closes the popover on any click outside the app.
    func popoverDidShow(_ notification: Notification) {
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            Task { @MainActor in self?.popover.performClose(nil) }
        }
    }

    func popoverDidClose(_ notification: Notification) {
        store.popoverVisible = false
        if let m = outsideClickMonitor { NSEvent.removeMonitor(m) }
        outsideClickMonitor = nil
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let wantsAgenda = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true
            || event?.modifierFlags.contains(.option) == true
        if !wantsAgenda, let meeting = store.joinable {
            joinMeeting(meeting)
            if popover.isShown { popover.performClose(nil) }
            return
        }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            // Show fresh data at once, and ask macOS to sync Google Calendar now.
            store.reload()
            store.refreshSources(force: true)
            store.popoverVisible = true
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        }
    }
}

/// Open the meeting link and remember it, so the menu bar stops offering Join.
@MainActor
func joinMeeting(_ meeting: Meeting) {
    guard let url = meeting.joinURL else { return }
    NSWorkspace.shared.open(url)
    CalendarStore.current?.markJoined(meeting)
}
