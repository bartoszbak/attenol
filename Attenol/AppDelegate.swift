import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private let toggleItem = NSMenuItem(title: "", action: #selector(toggle), keyEquivalent: "")
    private let desktop = BlackDesktop()
    private let focus = Focus()
    private let cursor = CustomCursor()
    private let cursorItem = NSMenuItem(title: "Use Custom Cursor", action: #selector(toggleCursor), keyEquivalent: "")
    private var isActive = false
    private var modeItems: [NSMenuItem] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        toggleItem.target = self

        menu.addItem(toggleItem)
        menu.addItem(.separator())
        modeItems = HideMode.allCases.map { mode in
            let item = NSMenuItem(title: mode.title, action: #selector(pickMode), keyEquivalent: "")
            item.target = self
            item.representedObject = mode
            return item
        }
        modeItems.forEach(menu.addItem)
        menu.addItem(.separator())
        cursorItem.target = self
        menu.addItem(cursorItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
            menu.addItem(.separator())
            menu.addItem(withTitle: "Attenol \(version)", action: nil, keyEquivalent: "")
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(clicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        cursor.update()
        refresh()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if cursor.isEnabled || cursor.needsRestore { cursor.restore() }
        guard isActive else { return .terminateNow }
        isActive = false
        desktop.hide()
        let restored = focus.setDoNotDisturb(false)
        Task {
            await restored.value
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            toggle()
        }
    }

    @objc private func toggle() {
        isActive.toggle()
        if isActive {
            desktop.show()
        } else {
            desktop.hide()
        }
        focus.setDoNotDisturb(isActive)
        refresh()
    }

    @objc private func pickMode(_ item: NSMenuItem) {
        guard let mode = item.representedObject as? HideMode else { return }
        desktop.mode = mode
        refresh()
    }

    @objc private func toggleCursor() {
        cursor.isEnabled.toggle()
        refresh()
    }

    private func refresh() {
        toggleItem.title = isActive ? "Pause" : "Start"
        for item in modeItems {
            item.state = item.representedObject as? HideMode == desktop.mode ? .on : .off
        }
        cursorItem.state = cursor.isEnabled ? .on : .off
        statusItem.button?.image = Self.icon(filled: isActive)
    }

    private static func icon(filled: Bool) -> NSImage {
        let outline = 2.5
        let image = NSImage(size: NSSize(width: 15, height: 15), flipped: false) { bounds in
            let disc = bounds.insetBy(dx: 1, dy: 1)
            if filled {
                NSBezierPath(ovalIn: disc).fill()
            } else {
                let ring = NSBezierPath(ovalIn: disc.insetBy(dx: outline / 2, dy: outline / 2))
                ring.lineWidth = outline
                ring.stroke()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = filled ? "Attenol is on" : "Attenol is off"
        return image
    }
}
