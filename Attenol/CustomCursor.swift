import AppKit
import MachO

@MainActor
final class CustomCursor {
    private static let key = "useCustomCursor"
    private static let appliedKey = "customCursorApplied"
    private static let originalsKey = "cursorRegistrationOriginals"
    private static let side: CGFloat = 17
    private static let tip = CGPoint(x: 14.5, y: 14.5)
    private static let ownName = "com.bartbak.attenol.cursor"
    private static let kept: Set<String> = ["com.apple.coregraphics.Empty"]

    var isEnabled = UserDefaults.standard.bool(forKey: key) {
        didSet {
            guard isEnabled != oldValue else { return }
            UserDefaults.standard.set(isEnabled, forKey: Self.key)
            update()
        }
    }

    private let server = CursorServer()
    private var watcher: SeedWatcher?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    func update() {
        if isEnabled {
            apply()
        } else if watcher != nil || needsRestore {
            restore()
        } else {
            // Older versions could clear the applied flag while leaving registrations behind.
            let cursor = Self.cursor()
            if registrationNames.contains(where: { server.copy($0)?.matches(cursor) == true }) {
                restore()
            }
        }
    }

    var needsRestore: Bool {
        UserDefaults.standard.bool(forKey: Self.appliedKey) ||
            UserDefaults.standard.dictionary(forKey: Self.originalsKey) != nil
    }

    private var registrationNames: [String] {
        let numbered = (0...43).map { "com.apple.cursor.\($0)" }
        return Set(server.namedCursors() + numbered + [Self.ownName]).subtracting(Self.kept).sorted()
    }

    func restore() {
        observers.forEach { $0.removeObserver($1) }
        observers = []
        watcher?.stop()
        watcher = nil
        let defaults = UserDefaults.standard
        let cursor = Self.cursor()
        var pending = defaults.dictionary(forKey: Self.originalsKey) as? [String: Bool] ?? [:]
        for name in registrationNames where pending[name] == nil && server.copy(name)?.matches(cursor) == true {
            pending[name] = Backup.load(name).map { !$0.matches(cursor) } ?? false
        }
        defaults.set(pending, forKey: Self.originalsKey)
        server.setDockOverride(false)
        server.unregisterAll()
        for (name, hadOriginal) in pending {
            let saved = hadOriginal ? Backup.load(name) : nil
            if let saved, !saved.matches(cursor) {
                guard server.register(name, saved) else { continue }
            } else if let current = server.copy(name), current.matches(cursor) {
                if let original = server.factoryCursor(name) {
                    guard server.register(name, original) else { continue }
                } else if !server.remove(name) {
                    continue
                }
            } else if hadOriginal && saved == nil && server.copy(name) == nil {
                continue
            }
            pending.removeValue(forKey: name)
        }
        server.refresh()
        if pending.isEmpty {
            defaults.removeObject(forKey: Self.originalsKey)
        } else {
            defaults.set(pending, forKey: Self.originalsKey)
        }
        defaults.set(!pending.isEmpty, forKey: Self.appliedKey)
    }

    private func apply() {
        server.letCursorChangeInBackground()
        let cursor = Self.cursor()
        let defaults = UserDefaults.standard
        var originals = defaults.dictionary(forKey: Self.originalsKey) as? [String: Bool] ?? [:]
        for name in registrationNames where originals[name] == nil {
            guard let current = server.copy(name) else {
                originals[name] = false
                continue
            }
            if current.matches(cursor) {
                originals[name] = Backup.load(name).map { !$0.matches(cursor) } ?? false
            } else if current.frames <= 24 && Backup.save(name, current) {
                originals[name] = true
            }
        }
        defaults.set(originals, forKey: Self.originalsKey)
        server.unregisterAll()
        for name in originals.keys {
            if server.register(name, cursor) {
                server.setCurrent(name)
            }
        }
        server.setCurrent(Self.ownName)
        server.setDockOverride(true)
        server.refresh()
        UserDefaults.standard.set(true, forKey: Self.appliedKey)
        if watcher == nil {
            let watcher = SeedWatcher(server: server, name: Self.ownName)
            watcher.start()
            self.watcher = watcher
        }
        if observers.isEmpty {
            observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didActivateApplicationNotification) { cursor in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    MainActor.assumeIsolated { cursor.refresh() }
                }
            }
            observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification) { $0.update() }
            observe(NotificationCenter.default, NSApplication.didChangeScreenParametersNotification) { $0.update() }
        }
    }

    private func refresh() {
        guard watcher != nil else { return }
        server.setCurrent(Self.ownName)
        server.setDockOverride(true)
        server.refresh()
    }

    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor (CustomCursor) -> Void
    ) {
        let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { action(self) }
            }
        }
        observers.append((center, observer))
    }

    private static func cursor() -> CursorImages {
        let size = CGSize(width: side, height: side)
        let images = [1, 2, 5, 10].compactMap { scale -> CGImage? in
            let pixels = Int(side) * scale
            guard let context = CGContext(
                data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            context.translateBy(x: 0, y: CGFloat(pixels))
            context.scaleBy(x: CGFloat(pixels) / 180, y: -CGFloat(pixels) / 180)
            let outline = shape()
            outline.lineWidth = 20
            outline.lineJoinStyle = .round
            NSColor.white.setStroke()
            outline.stroke()
            NSColor.black.setFill()
            shape().fill()
            NSGraphicsContext.restoreGraphicsState()
            return context.makeImage()
        }
        return CursorImages(
            size: size, hotSpot: CGPoint(x: tip.x * side / 180, y: tip.y * side / 180),
            frames: 1, duration: 0, images: images
        )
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

struct CursorImages {
    var size: CGSize
    var hotSpot: CGPoint
    var frames: Int
    var duration: Double
    var images: [CGImage]

    func matches(_ other: CursorImages) -> Bool {
        // WindowServer rounds hotspot coordinates to single precision.
        size == other.size && Float(hotSpot.x) == Float(other.hotSpot.x) &&
            Float(hotSpot.y) == Float(other.hotSpot.y)
    }
}

private enum Backup {
    private static var folder: URL {
        URL.applicationSupportDirectory.appending(path: "Attenol/Cursors", directoryHint: .isDirectory)
    }

    static func save(_ name: String, _ cursor: CursorImages) -> Bool {
        let pictures = cursor.images.compactMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
        guard pictures.count == cursor.images.count else { return false }
        let record: [String: Any] = [
            "width": cursor.size.width, "height": cursor.size.height,
            "hotX": cursor.hotSpot.x, "hotY": cursor.hotSpot.y,
            "frames": cursor.frames, "duration": cursor.duration, "images": pictures,
        ]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let data = try? PropertyListSerialization.data(fromPropertyList: record, format: .binary, options: 0)
        else { return false }
        return (try? data.write(to: folder.appending(path: name + ".plist"), options: .atomic)) != nil
    }

    static func load(_ name: String) -> CursorImages? {
        guard let data = try? Data(contentsOf: folder.appending(path: name + ".plist")),
            let record = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
            let width = record["width"] as? Double, let height = record["height"] as? Double,
            let hotX = record["hotX"] as? Double, let hotY = record["hotY"] as? Double,
            let frames = record["frames"] as? Int, let duration = record["duration"] as? Double,
            let pictures = record["images"] as? [Data]
        else { return nil }
        let images = pictures.compactMap { NSBitmapImageRep(data: $0)?.cgImage }
        guard images.count == pictures.count, !images.isEmpty else { return nil }
        return CursorImages(
            size: CGSize(width: width, height: height), hotSpot: CGPoint(x: hotX, y: hotY),
            frames: frames, duration: duration, images: images
        )
    }
}

private final class SeedWatcher: @unchecked Sendable {
    private let server: CursorServer
    private let name: String
    private let lock = NSLock()
    private var running = true
    private let finished = DispatchSemaphore(value: 0)

    init(server: CursorServer, name: String) {
        self.server = server
        self.name = name
    }

    func start() {
        let thread = Thread { [self] in
            var last: Int32 = -1
            var hurryUntil = Date.distantPast
            while lock.withLock({ running }) {
                let seed = server.seed()
                if seed != last {
                    server.setCurrent(name)
                    last = server.seed()
                    hurryUntil = Date.now.addingTimeInterval(0.3)
                }
                usleep(Date.now < hurryUntil ? 500 : 4000)
            }
            finished.signal()
        }
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    func stop() {
        lock.withLock { running = false }
        finished.wait()
    }
}

private final class CursorServer: @unchecked Sendable {
    private typealias Connection = @convention(c) () -> Int32
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
    private typealias Register = @convention(c) (
        Int32, UnsafePointer<CChar>, Bool, Bool, CGSize, CGPoint, UInt, CGFloat, CFArray, UnsafeMutablePointer<Int32>
    ) -> Int32
    private typealias Copy = @convention(c) (
        Int32, UnsafePointer<CChar>, UnsafeMutablePointer<CGSize>, UnsafeMutablePointer<CGPoint>,
        UnsafeMutablePointer<UInt>, UnsafeMutablePointer<CGFloat>, UnsafeMutablePointer<Unmanaged<CFArray>?>
    ) -> Int32
    private typealias SetRegistered = @convention(c) (Int32, UnsafePointer<CChar>, UnsafeMutablePointer<Int32>) -> Int32
    private typealias Remove = @convention(c) (Int32, UnsafePointer<CChar>, Bool) -> Int32
    private typealias WithConnection = @convention(c) (Int32) -> Int32
    private typealias WithNumber = @convention(c) (Int32, Int32) -> Int32
    private typealias WithFlag = @convention(c) (Int32, Bool) -> Void
    private typealias GetScale = @convention(c) (Int32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetScale = @convention(c) (Int32, Float) -> Int32
    private typealias Name = @convention(c) (Int32) -> UnsafePointer<CChar>?
    private typealias Seed = @convention(c) () -> Int32

    private static func load<T>(_ name: String, _ type: T.Type) -> T? {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: type) }
    }

    private let connection = load("CGSMainConnectionID", Connection.self)?() ?? 0
    private let setProperty = load("CGSSetConnectionProperty", SetProperty.self)
    private let registerImages = load("CGSRegisterCursorWithImages", Register.self)
    private let copyImages = load("CGSCopyRegisteredCursorImages", Copy.self)
    private let setRegistered = load("CGSSetRegisteredCursor", SetRegistered.self)
    private let removeRegistered = load("CGSRemoveRegisteredCursor", Remove.self)
    private let unregisterCore = load("CoreCursorUnregisterAll", WithConnection.self)
    private let setCore = load("CoreCursorSet", WithNumber.self)
    private let setSystemDefined = load("CGSSetSystemDefinedCursor", WithNumber.self)
    private let dockOverride = load("CGSSetDockCursorOverride", WithFlag.self)
    private let getScale = load("CGSGetCursorScale", GetScale.self)
    private let setScale = load("CGSSetCursorScale", SetScale.self)
    private let systemName = load("CGSCursorNameForSystemCursor", Name.self)
    private let currentSeed = load("CGSCurrentCursorSeed", Seed.self)

    func letCursorChangeInBackground() {
        _ = setProperty?(connection, connection, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }

    func namedCursors() -> [String] {
        guard let systemName else { return [] }
        let names = (0..<128).compactMap { systemName(Int32($0)).map { String(cString: $0) } }
        return Array(Set(names)).sorted()
    }

    func factoryCursor(_ name: String) -> CursorImages? {
        guard let systemName, let id = (0..<128).first(where: {
            systemName(Int32($0)).map { String(cString: $0) == name } ?? false
        }) else { return nil }
        return FactoryCursors.load(id)
    }

    func copy(_ name: String) -> CursorImages? {
        var size = CGSize.zero
        var hotSpot = CGPoint.zero
        var frames: UInt = 0
        var duration: CGFloat = 0
        var images: Unmanaged<CFArray>?
        guard copyImages?(connection, name, &size, &hotSpot, &frames, &duration, &images) == 0,
            let list = images?.takeRetainedValue() as? [CGImage], !list.isEmpty
        else { return nil }
        return CursorImages(size: size, hotSpot: hotSpot, frames: Int(frames), duration: duration, images: list)
    }

    func register(_ name: String, _ cursor: CursorImages) -> Bool {
        var seed: Int32 = 0
        return registerImages?(
            connection, name, true, true, cursor.size, cursor.hotSpot, UInt(cursor.frames), cursor.duration,
            cursor.images as CFArray, &seed
        ) == 0
    }

    func setCurrent(_ name: String) {
        var seed: Int32 = 0
        _ = setRegistered?(connection, name, &seed)
    }

    func remove(_ name: String) -> Bool {
        removeRegistered?(connection, name, false) == 0
    }

    func unregisterAll() {
        _ = unregisterCore?(connection)
        for number in Int32(0)...43 {
            _ = setCore?(connection, number)
        }
    }

    func setDockOverride(_ overrides: Bool) {
        dockOverride?(connection, overrides)
    }

    func refresh() {
        _ = setSystemDefined?(connection, 0)
        var scale: Float = 1
        guard getScale?(connection, &scale) == 0 else { return }
        _ = setScale?(connection, scale + 0.01)
        _ = setScale?(connection, scale)
    }

    func seed() -> Int32 {
        currentSeed?() ?? 0
    }
}

// Older releases sometimes overwrote both the registration and its backup.
// Read the factory artwork from the installed OS only for those damaged entries.
private enum FactoryCursors {
    static func load(_ id: Int) -> CursorImages? {
        let path = "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/CursorAsset"
        guard let library = dlopen(path, RTLD_LAZY | RTLD_LOCAL) else { return nil }
        defer { dlclose(library) }
        guard let table = dlsym(library, "cursors") else { return nil }
        var info = Dl_info()
        guard dladdr(table, &info) != 0, let base = info.dli_fbase else { return nil }
        let header = base.assumingMemoryBound(to: mach_header_64.self)
        func section(_ segment: String) -> Range<UInt>? {
            var length: UInt = 0
            guard let data = getsectiondata(header, segment, "__const", &length) else { return nil }
            let start = UInt(bitPattern: data)
            return start..<(start + length)
        }
        guard let records = section("__DATA_CONST"), let pixels = section("__TEXT") else { return nil }
        func fits(_ pointer: UnsafeRawPointer, _ bytes: Int, in section: Range<UInt>) -> Bool {
            let start = UInt(bitPattern: pointer)
            return section.contains(start) && UInt(bytes) <= section.upperBound - start
        }
        for index in 0..<128 {
            let entry = UnsafeRawPointer(table + index * 16)
            guard fits(entry, 16, in: records),
                  let record = entry.load(fromByteOffset: 8, as: UnsafeRawPointer?.self) else { break }
            guard entry.load(as: Int.self) == id else { continue }
            guard fits(record, 56, in: records) else { return nil }
            let size = record.load(as: CGSize.self)
            let hotSpot = record.load(fromByteOffset: 16, as: CGPoint.self)
            let frames = record.load(fromByteOffset: 32, as: Int.self)
            let duration = record.load(fromByteOffset: 40, as: Float.self)
            let count = record.load(fromByteOffset: 48, as: Int.self)
            guard (1...128).contains(frames), (1...16).contains(count),
                  fits(record, 56 + count * 8, in: records) else { return nil }
            var images: [CGImage] = []
            for index in 0..<count {
                guard let bitmap = record.load(fromByteOffset: 56 + index * 8, as: UnsafeRawPointer?.self),
                      fits(bitmap, 32, in: pixels) else { return nil }
                let width = bitmap.load(as: Int.self)
                let height = bitmap.load(fromByteOffset: 8, as: Int.self)
                guard (1...4096).contains(width), (1...4096).contains(height) else { return nil }
                let frameBytes = width * height * 4
                let length = frameBytes * frames
                guard fits(bitmap + 32, length, in: pixels) else { return nil }
                // CoreGraphics accepts up to 24 frames. Keep the factory wait animation's loop duration.
                let frameCount = min(frames, 24)
                var data = Data(capacity: frameBytes * frameCount)
                for frame in 0..<frameCount {
                    let source = bitmap + 32 + (frame * frames / frameCount) * frameBytes
                    data.append(source.assumingMemoryBound(to: UInt8.self), count: frameBytes)
                }
                guard let provider = CGDataProvider(data: data as CFData),
                      let image = CGImage(width: width, height: height * frameCount, bitsPerComponent: 8,
                        bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)],
                        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
                else { return nil }
                images.append(image)
            }
            let frameCount = min(frames, 24)
            return CursorImages(size: size, hotSpot: hotSpot, frames: frameCount,
                                duration: Double(duration) * Double(frames) / Double(frameCount), images: images)
        }
        return nil
    }
}
