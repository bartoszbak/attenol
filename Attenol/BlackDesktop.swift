import AppKit
import ScreenCaptureKit

enum HideMode: String, CaseIterable {
    case wallpaperAndIcons
    case icons
    case wallpaper

    private static let key = "hideMode"

    static var saved: HideMode {
        get { UserDefaults.standard.string(forKey: key).flatMap(HideMode.init) ?? .wallpaperAndIcons }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }

    var title: String {
        switch self {
        case .wallpaperAndIcons: "Hide Wallpaper and Icons"
        case .icons: "Hide Icons"
        case .wallpaper: "Hide Wallpaper"
        }
    }
}

@MainActor
final class BlackDesktop {
    var mode = HideMode.saved {
        didSet {
            guard mode != oldValue else { return }
            HideMode.saved = mode
            if isShown { cover() }
        }
    }

    private var covers: [NSWindow] = []
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var wallpaperTimer: Timer?
    private var wallpaperStore: DispatchSourceFileSystemObject?
    private var isShown = false
    private var askedToCapture = false

    func show() {
        isShown = true
        cover()
        observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) { $0.cover() }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.activeSpaceDidChangeNotification) { $0.paint() }
        wallpaperTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.paint() }
        }
        watchWallpaperStore()
    }

    func hide() {
        isShown = false
        observers.forEach { $0.removeObserver($1) }
        observers = []
        wallpaperTimer?.invalidate()
        wallpaperTimer = nil
        wallpaperStore?.cancel()
        wallpaperStore = nil
        covers.forEach { $0.close() }
        covers = []
    }

    private func watchWallpaperStore() {
        let store = URL.applicationSupportDirectory.appending(path: "com.apple.wallpaper/Store").path
        let descriptor = open(store, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: [.write, .rename, .delete], queue: .main
        )
        source.setEventHandler { [weak self] in
            for delay in [0.3, 1.5] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    MainActor.assumeIsolated { self?.paint() }
                }
            }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        wallpaperStore = source
    }

    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor (BlackDesktop) -> Void
    ) {
        let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
        observers.append((center, observer))
    }

    private var level: NSWindow.Level {
        let icons = Int(CGWindowLevelForKey(.desktopIconWindow))
        return NSWindow.Level(mode == .wallpaper ? icons - 1 : icons + 1)
    }

    private func cover() {
        covers.forEach { $0.close() }
        covers = NSScreen.screens.map { screen in
            let cover = NSPanel(
                contentRect: screen.frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            cover.level = level
            cover.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            cover.backgroundColor = .black
            cover.hasShadow = false
            cover.hidesOnDeactivate = false
            cover.isReleasedWhenClosed = false
            cover.ignoresMouseEvents = mode == .wallpaper
            cover.contentView?.wantsLayer = true
            cover.alphaValue = mode == .icons && CGPreflightScreenCaptureAccess() ? 0 : 1
            cover.setFrame(screen.frame, display: false)
            return cover
        }
        paint()
        covers.forEach { $0.orderFrontRegardless() }
    }

    private func paint() {
        guard mode == .icons else {
            for cover in covers {
                cover.contentView?.layer?.contents = nil
                cover.contentView?.layer?.backgroundColor = .black
            }
            return
        }
        guard canCapture else {
            covers.forEach(paintFromFile)
            return
        }
        Task { await paintFromScreen() }
    }

    private var canCapture: Bool {
        if CGPreflightScreenCaptureAccess() { return true }
        guard !askedToCapture, hasWallpaperApp else { return false }
        askedToCapture = true
        return CGRequestScreenCaptureAccess()
    }

    private var hasWallpaperApp: Bool {
        let icons = Int(CGWindowLevelForKey(.desktopIconWindow))
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]] ?? []
        return windows.contains { window in
            guard let layer = window[kCGWindowLayer] as? Int, layer < icons,
                let pid = window[kCGWindowOwnerPID] as? pid_t, pid != ProcessInfo.processInfo.processIdentifier,
                let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier
            else { return false }
            return !bundle.hasPrefix("com.apple.")
        }
    }

    private func paintFromScreen() async {
        let icons = Int(CGWindowLevelForKey(.desktopIconWindow))
        let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let beneath = content?.windows.filter { $0.windowLayer < icons } ?? []
        for cover in covers {
            guard let screen = cover.screen,
                let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
                let display = content?.displays.first(where: { $0.displayID == id })
            else {
                paintFromFile(cover)
                continue
            }
            let configuration = SCStreamConfiguration()
            configuration.width = Int(screen.frame.width * screen.backingScaleFactor)
            configuration.height = Int(screen.frame.height * screen.backingScaleFactor)
            configuration.showsCursor = false
            let image = try? await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(display: display, including: beneath), configuration: configuration
            )
            guard isShown, mode == .icons, covers.contains(cover) else { continue }
            guard let image, let layer = cover.contentView?.layer else {
                paintFromFile(cover)
                continue
            }
            layer.contentsGravity = .resize
            layer.contents = image
            cover.alphaValue = 1
        }
    }

    private func paintFromFile(_ cover: NSWindow) {
        cover.alphaValue = 1
        guard let layer = cover.contentView?.layer else { return }
        guard let screen = cover.screen ?? NSScreen.main,
            let url = NSWorkspace.shared.desktopImageURL(for: screen),
            let image = NSImage(contentsOf: url)
        else {
            layer.contents = nil
            layer.backgroundColor = .black
            return
        }
        let options = NSWorkspace.shared.desktopImageOptions(for: screen) ?? [:]
        let scaling = (options[.imageScaling] as? NSNumber)
            .flatMap { NSImageScaling(rawValue: $0.uintValue) } ?? .scaleProportionallyUpOrDown
        let clips = (options[.allowClipping] as? NSNumber)?.boolValue ?? true
        switch scaling {
        case .scaleAxesIndependently: layer.contentsGravity = .resize
        case .scaleNone: layer.contentsGravity = .center
        default: layer.contentsGravity = clips ? .resizeAspectFill : .resizeAspect
        }
        layer.masksToBounds = true
        layer.contentsScale = screen.backingScaleFactor
        layer.backgroundColor = ((options[.fillColor] as? NSColor) ?? .black).cgColor
        layer.contents = image
    }
}
