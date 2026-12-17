import SwiftUI
import AppKit
import Combine

@main
struct NextMeetingApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        let args = CommandLine.arguments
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

        store.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                // objectWillChange fires before the value changes. Wait one turn.
                DispatchQueue.main.async { self?.refreshIcon() }
            }
            .store(in: &bag)
        refreshIcon()
    }

    private func refreshIcon() {
        guard let button = item.button else { return }
        let icon = MenuIcon.render(store: store)
        button.image = icon.image
        button.toolTip = icon.tooltip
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
            store.reload()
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
