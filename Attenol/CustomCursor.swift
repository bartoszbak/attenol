import AppKit
import Carbon

@MainActor
final class CustomCursor {
    private static let key = "useCustomCursor"
    private static let side: CGFloat = 20
    private static let tip = CGPoint(x: 14.5, y: 14.5)
    private static let events: NSEvent.EventTypeMask = [
        .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
        .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp,
    ]

    var isEnabled = UserDefaults.standard.bool(forKey: key) {
        didSet {
            guard isEnabled != oldValue else { return }
            UserDefaults.standard.set(isEnabled, forKey: Self.key)
            update()
        }
    }

    private let windowServer = WindowServer()
    private var window: NSWindow?
    private var monitors: [Any] = []
    private var idleTimer: Timer?
    private var burstTimer: Timer?
    private var lastMove = Date.distantPast
    private var hides = 0
    private var ownSeed: Int32?
    private lazy var pointer = NSCursor(
        image: Self.image(NSSize(width: Self.side, height: Self.side)),
        hotSpot: NSPoint(x: Self.tip.x * Self.side / 180, y: Self.tip.y * Self.side / 180)
    )
    private var isSuspended = false

    func update() {
        if isEnabled && !isSuspended {
            start()
        } else {
            stop()
        }
    }

    func suspend() {
        isSuspended = true
        update()
    }

    func resume() {
        isSuspended = false
        update()
    }

    private func start() {
        guard monitors.isEmpty else { return }
        windowServer.letCursorChangeInBackground()
        if let global = NSEvent.addGlobalMonitorForEvents(matching: Self.events, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.moved() }
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: Self.events, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.moved() }
            return event
        }) {
            monitors.append(local)
        }
        idleTimer = schedule(every: 1.0 / 30) { $0.follow() }
        follow()
    }

    private func moved() {
        lastMove = .now
        follow()
        guard burstTimer == nil else { return }
        burstTimer = schedule(every: 1.0 / 60) { cursor in
            if Date.now.timeIntervalSince(cursor.lastMove) > 0.5 {
                cursor.burstTimer?.invalidate()
                cursor.burstTimer = nil
            }
            cursor.follow()
        }
    }

    private func schedule(every interval: TimeInterval, _ action: @escaping @MainActor (CustomCursor) -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
        timer.tolerance = interval / 5
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    private func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        idleTimer?.invalidate()
        idleTimer = nil
        burstTimer?.invalidate()
        burstTimer = nil
        showSystemCursor()
        window?.orderOut(nil)
        if ownSeed != nil {
            ownSeed = nil
            NSCursor.arrow.set()
        }
    }

    private func follow() {
        if windowServer.cursorSeed() != ownSeed {
            pointer.set()
            ownSeed = windowServer.cursorSeed()
        }
        guard !IsSecureEventInputEnabled() else {
            showSystemCursor()
            window?.orderOut(nil)
            return
        }
        let window = self.window ?? makeWindow()
        let mouse = NSEvent.mouseLocation
        let scale = Self.side / 180
        window.setFrameOrigin(NSPoint(x: mouse.x - Self.tip.x * scale, y: mouse.y - Self.side + Self.tip.y * scale))
        if !window.isVisible { window.orderFrontRegardless() }
        hideSystemCursor()
    }

    private func hideSystemCursor() {
        guard hides == 0 || windowServer.isCursorVisible() else { return }
        CGDisplayHideCursor(CGMainDisplayID())
        hides += 1
    }

    private func showSystemCursor() {
        for _ in 0..<hides {
            CGDisplayShowCursor(CGMainDisplayID())
        }
        hides = 0
    }

    private func makeWindow() -> NSWindow {
        let size = NSSize(width: Self.side, height: Self.side)
        let window = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.level = NSWindow.Level(Int(CGWindowLevelForKey(.cursorWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        let view = NSImageView(frame: NSRect(origin: .zero, size: size))
        view.image = Self.image(size)
        view.imageScaling = .scaleNone
        window.contentView = view
        self.window = window
        return window
    }

    private static func image(_ size: NSSize) -> NSImage {
        NSImage(size: size, flipped: true) { bounds in
            let transform = AffineTransform(scale: bounds.width / 180)
            let outline = shape()
            outline.transform(using: transform)
            outline.lineWidth = 20 * bounds.width / 180
            outline.lineJoinStyle = .round
            NSColor.white.setStroke()
            outline.stroke()
            let body = shape()
            body.transform(using: transform)
            NSColor.black.setFill()
            body.fill()
            return true
        }
    }

    private static func shape() -> NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 24.6343, y: 10))
        path.curve(to: NSPoint(x: 58.1257, y: 17.3388),
                   controlPoint1: NSPoint(x: 32.4707, y: 9.99997), controlPoint2: NSPoint(x: 47.5877, y: 14.6256))
        path.line(to: NSPoint(x: 141.978, y: 38.8604))
        path.curve(to: NSPoint(x: 168.355, y: 51.935),
                   controlPoint1: NSPoint(x: 151.272, y: 41.2331), controlPoint2: NSPoint(x: 163.799, y: 42.0179))
        path.curve(to: NSPoint(x: 163.27, y: 72.8679),
                   controlPoint1: NSPoint(x: 171.634, y: 59.0692), controlPoint2: NSPoint(x: 169.917, y: 68.161))
        path.curve(to: NSPoint(x: 153.982, y: 77.7659),
                   controlPoint1: NSPoint(x: 160.373, y: 74.7899), controlPoint2: NSPoint(x: 157.129, y: 76.3092))
        path.curve(to: NSPoint(x: 114.26, y: 96.7155),
                   controlPoint1: NSPoint(x: 140.674, y: 83.9296), controlPoint2: NSPoint(x: 127.542, y: 90.4891))
        path.curve(to: NSPoint(x: 106.621, y: 100.757),
                   controlPoint1: NSPoint(x: 110.262, y: 98.5902), controlPoint2: NSPoint(x: 108.262, y: 99.5275))
        path.curve(to: NSPoint(x: 102.754, y: 104.574),
                   controlPoint1: NSPoint(x: 105.148, y: 101.859), controlPoint2: NSPoint(x: 103.876, y: 103.116))
        path.curve(to: NSPoint(x: 98.7855, y: 111.811),
                   controlPoint1: NSPoint(x: 101.504, y: 106.2), controlPoint2: NSPoint(x: 100.598, y: 108.07))
        path.curve(to: NSPoint(x: 83.0832, y: 144.616),
                   controlPoint1: NSPoint(x: 93.4996, y: 122.721), controlPoint2: NSPoint(x: 88.3383, y: 133.694))
        path.curve(to: NSPoint(x: 74.1421, y: 162.55),
                   controlPoint1: NSPoint(x: 80.3039, y: 150.421), controlPoint2: NSPoint(x: 77.4247, y: 157.149))
        path.curve(to: NSPoint(x: 47.92, y: 164.747),
                   controlPoint1: NSPoint(x: 68.5408, y: 171.535), controlPoint2: NSPoint(x: 54.9402, y: 172.256))
        path.curve(to: NSPoint(x: 39.9427, y: 142.929),
                   controlPoint1: NSPoint(x: 43.374, y: 159.886), controlPoint2: NSPoint(x: 41.6586, y: 149.415))
        path.curve(to: NSPoint(x: 10.5351, y: 31.2396),
                   controlPoint1: NSPoint(x: 30.1264, y: 105.714), controlPoint2: NSPoint(x: 19.7495, y: 68.6081))
        path.curve(to: NSPoint(x: 24.6343, y: 10),
                   controlPoint1: NSPoint(x: 7.97193, y: 20.8443), controlPoint2: NSPoint(x: 14.9535, y: 10))
        path.close()
        return path
    }
}

@MainActor
private final class WindowServer {
    private typealias Connection = @convention(c) () -> Int32
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
    private typealias Visible = @convention(c) () -> Int32
    private typealias Seed = @convention(c) () -> Int32

    private let handle = UnsafeMutableRawPointer(bitPattern: -2)
    private var changesInBackground = false
    private lazy var visible: Visible? = dlsym(handle, "CGCursorIsVisible").map { unsafeBitCast($0, to: Visible.self) }

    private lazy var seed: Seed? = dlsym(handle, "CGSCurrentCursorSeed").map { unsafeBitCast($0, to: Seed.self) }

    func cursorSeed() -> Int32 {
        seed?() ?? 0
    }

    func isCursorVisible() -> Bool {
        visible.map { $0() != 0 } ?? false
    }

    func letCursorChangeInBackground() {
        guard !changesInBackground,
            let connection = dlsym(handle, "_CGSDefaultConnection"),
            let setProperty = dlsym(handle, "CGSSetConnectionProperty")
        else { return }
        let id = unsafeBitCast(connection, to: Connection.self)()
        let error = unsafeBitCast(setProperty, to: SetProperty.self)(
            id, id, "SetsCursorInBackground" as CFString, kCFBooleanTrue
        )
        changesInBackground = error == 0
    }
}
