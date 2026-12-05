import Foundation
import os

/// Direct bindings to the private `MultitouchSupport.framework` via dlopen/dlsym.
///
/// Why not OpenMultitouchSupport: its `MTDeviceCreateDefault()` picks the **Touch Bar** on MacBook
/// Pros that have one (on this M1 MacBook Pro the default device is family 176, surface 23212x810,
/// sensor 2x60 — a long thin strip), so it delivered zero trackpad frames. OMS has no device
/// selection API, so we enumerate `MTDeviceCreateList()` ourselves, skip the Touch Bar and register
/// on the trackpad(s) instead.
///
/// The C layout below is copied from the framework's own headers (see
/// Packages/Vendor/OpenMultitouchSupport/Framework/OpenMultitouchSupportXCF/OpenMTInternal.h),
/// which is the same layout used by M5MultitouchSupport and friends on Apple Silicon.
///
/// Everything here is passive: we only register a contact-frame observer, we never consume or
/// swallow input events, so normal cursor use is unaffected. Any missing symbol/device just means
/// "log once and stay idle" — nothing here can crash the app.
enum MultitouchPrivate {
    static let log = Logger(subsystem: "dev.settle.SettleTrackpad", category: "multitouch")

    // MARK: - C layout (must match the framework exactly)

    struct MTPoint { var x: Float = 0; var y: Float = 0 }
    struct MTVector { var position: MTPoint = MTPoint(); var velocity: MTPoint = MTPoint() }

    /// One finger in a contact frame. Offsets: frame 0, timestamp 8, identifier 16, state 20,
    /// fingerId 24, handId 28, normalizedPosition 32 (16 B), total 48, pressure 52, angle 56,
    /// majorAxis 60, minorAxis 64, absolutePosition 68 (16 B), field14 84, field15 88, density 92.
    /// (Default values are Swift-only; they do not change the C layout.)
    struct MTTouch {
        var frame: Int32 = 0
        var timestamp: Double = 0
        var identifier: Int32 = 0
        var state: Int32 = 0
        var fingerId: Int32 = 0
        var handId: Int32 = 0
        var normalizedPosition: MTVector = MTVector()
        var total: Float = 0      // total capacitance
        var pressure: Float = 0   // Force Touch pressure (gram-force-ish; what OMS/TrackWeight expose)
        var angle: Float = 0
        var majorAxis: Float = 0
        var minorAxis: Float = 0
        var absolutePosition: MTVector = MTVector()
        var field14: Int32 = 0
        var field15: Int32 = 0
        var density: Float = 0
    }

    enum MTTouchState: Int32 {
        case notTracking = 0, startInRange = 1, hoverInRange = 2, makeTouch = 3,
             touching = 4, breakTouch = 5, lingerInRange = 6, outOfRange = 7
    }

    typealias Device = OpaquePointer
    typealias Touch = MTTouch

    typealias CreateListFn = @convention(c) () -> CFArray?
    typealias RegisterCallbackFn = @convention(c) (Device, OpaquePointer) -> Void
    typealias UnregisterCallbackFn = @convention(c) (Device, OpaquePointer) -> Void
    typealias StartFn = @convention(c) (Device, Int32) -> Int32   // OSStatus MTDeviceStart(dev, mode)
    typealias StopFn = @convention(c) (Device) -> Int32            // OSStatus MTDeviceStop(dev)
    typealias BoolFn = @convention(c) (Device) -> Bool             // MTDeviceIsBuiltIn / IsRunning
    typealias IntOutFn = @convention(c) (Device, UnsafeMutablePointer<Int32>) -> Int32
    typealias SizeOutFn = @convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32

    /// void (*)(MTDeviceRef, MTTouch[], int numTouches, double timestamp, int frame)
    /// (non-optional raw pointer: @convention(c) cannot represent Optional pointers)
    typealias FrameCallback = @convention(c) (Device, UnsafeRawPointer, Int32, Double, Int32) -> Void

    // MARK: - Global sink (C callbacks cannot capture context)

    private static let sinkLock = NSLock()
    private static var sink: ((Device, [Touch], Double) -> Void)?

    /// The C trampoline. Captures nothing, so it is a plain C function pointer.
    static let frameCallback: FrameCallback = { device, touches, count, timestamp, _frame in
        sinkLock.lock()
        let handler = sink
        sinkLock.unlock()
        guard let handler, count > 0 else { return }
        // DECISION: bind the raw pointer first, then build the buffer — on Swift 6.4,
        // UnsafeRawBufferPointer.assumingMemoryBound(to:) drops the count (returns 0 elements).
        let typed = touches.assumingMemoryBound(to: Touch.self)
        let buffer = UnsafeBufferPointer(start: typed, count: Int(count))
        handler(device, Array(buffer), timestamp)
    }

    static func setSink(_ handler: ((Device, [Touch], Double) -> Void)?) {
        sinkLock.lock()
        sink = handler
        sinkLock.unlock()
    }

    // MARK: - Session

    /// One live session against the private framework: owns the dlopen handle, the selected
    /// devices and the registered callback.
    final class Session: @unchecked Sendable {
        private let handle: UnsafeMutableRawPointer?
        private var devices: [Device] = []
        private(set) var descriptions: [String] = []
        private(set) var active = false

        var onFrame: ((Device, [MultitouchPrivate.Touch], Double) -> Void)?

        init?() {
            // DECISION: the framework binary is not on disk on macOS 27 (dyld shared cache);
            // dlopen by install path still resolves it.
            guard let h = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport",
                                 RTLD_NOW | RTLD_LOCAL) else {
                MultitouchPrivate.log.error("dlopen MultitouchSupport failed: \(String(cString: dlerror()), privacy: .public)")
                return nil
            }
            handle = h
        }

        private func symbol<T>(_ name: String) -> T? {
            guard let handle, let p = dlsym(handle, name) else { return nil }
            return unsafeBitCast(p, to: T.self)
        }

        /// Human-readable descriptor of one device, for the probe log.
        private func describe(_ dev: Device, selected: Bool) -> String {
            var fam = Int32(-1), drv = Int32(-1), sw = Int32(-1), sh = Int32(-1), rows = Int32(-1), cols = Int32(-1)
            if let f = symbol("MTDeviceGetFamilyID") as IntOutFn?, f(dev, &fam) != 0 { fam = -1 }
            if let f = symbol("MTDeviceGetDriverType") as IntOutFn?, f(dev, &drv) != 0 { drv = -1 }
            if let f = symbol("MTDeviceGetSensorSurfaceDimensions") as SizeOutFn?, f(dev, &sw, &sh) != 0 { sw = -1; sh = -1 }
            if let f = symbol("MTDeviceGetSensorDimensions") as SizeOutFn?, f(dev, &rows, &cols) != 0 { rows = -1; cols = -1 }
            let builtIn = (symbol("MTDeviceIsBuiltIn") as BoolFn?)?(dev) ?? false
            return String(format: "device family=%d driver=%d surface=%dx%d sensor=%dx%d builtIn=%@%@",
                          fam, drv, sw, sh, rows, cols, builtIn ? "true" : "false",
                          selected ? "  <-- SELECTED (trackpad)" : "  (skipped)")
        }

        /// DECISION (Touch Bar detection): a device is the Touch Bar if familyID == 176, or its
        /// sensor surface is a long thin strip (width > 5 x height), or its sensor grid has only
        /// 2 rows. Measured on the M1 MacBook Pro: Touch Bar = family 176, surface 23212x810,
        /// sensor 2x60; built-in trackpad = family 107, surface 12740x7759, sensor 18x26.
        private func isTouchBar(family: Int32, surfaceW: Int32, surfaceH: Int32, sensorRows: Int32) -> Bool {
            if family == 176 { return true }
            if surfaceW > 0, surfaceH > 0, Double(surfaceW) > 5.0 * Double(surfaceH) { return true }
            if sensorRows == 2 { return true }
            return false
        }

        /// Enumerate all multitouch devices, skip the Touch Bar, register a contact-frame callback
        /// on every remaining trackpad (built-in and external, e.g. Magic Trackpad) and start them.
        @discardableResult
        func start() -> Bool {
            guard !active else { return true }
            guard let createList = symbol("MTDeviceCreateList") as CreateListFn?,
                  let register = symbol("MTRegisterContactFrameCallback") as RegisterCallbackFn?,
                  let startDevice = symbol("MTDeviceStart") as StartFn? else {
                MultitouchPrivate.log.error("MultitouchSupport symbols missing; staying idle")
                return false
            }
            guard let list = createList() else {
                MultitouchPrivate.log.error("MTDeviceCreateList returned nil; staying idle")
                return false
            }
            // DECISION: MTRegisterContactFrameCallbackWithRefcon exists on macOS 27 but its
            // refcon signature is not in the available headers; the plain callback (the one
            // OpenMultitouchSupport uses) is routed through a global sink instead.
            let callbackPtr = unsafeBitCast(MultitouchPrivate.frameCallback, to: OpaquePointer.self)

            let count = CFArrayGetCount(list)
            var chosen: [Device] = []
            for i in 0..<count {
                guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
                let dev = OpaquePointer(raw)
                var fam = Int32(-1), sw = Int32(-1), sh = Int32(-1), rows = Int32(-1), cols = Int32(-1)
                if let f = symbol("MTDeviceGetFamilyID") as IntOutFn? { _ = f(dev, &fam) }
                if let f = symbol("MTDeviceGetSensorSurfaceDimensions") as SizeOutFn? { _ = f(dev, &sw, &sh) }
                if let f = symbol("MTDeviceGetSensorDimensions") as SizeOutFn? { _ = f(dev, &rows, &cols) }
                if isTouchBar(family: fam, surfaceW: sw, surfaceH: sh, sensorRows: rows) {
                    descriptions.append(describe(dev, selected: false))
                    continue
                }
                descriptions.append(describe(dev, selected: true))
                chosen.append(dev)
            }
            guard !chosen.isEmpty else {
                MultitouchPrivate.log.error("no trackpad found (only Touch Bar?); staying idle")
                return false
            }

            MultitouchPrivate.setSink { [weak self] device, touches, timestamp in
                self?.onFrame?(device, touches, timestamp)
            }
            for dev in chosen {
                register(dev, callbackPtr)
                let err = startDevice(dev, 0) // mode 0, same as OpenMultitouchSupport
                if err != 0 {
                    MultitouchPrivate.log.error("MTDeviceStart failed err=\(err) for one device; continuing")
                }
                devices.append(dev)
            }
            active = true
            return true
        }

        func stop() {
            guard active else { return }
            active = false
            MultitouchPrivate.setSink(nil)
            if let unregister = symbol("MTUnregisterContactFrameCallback") as UnregisterCallbackFn?,
               let stopDevice = symbol("MTDeviceStop") as StopFn?,
               let isRunning = symbol("MTDeviceIsRunning") as BoolFn? {
                let callbackPtr = unsafeBitCast(MultitouchPrivate.frameCallback, to: OpaquePointer.self)
                for dev in devices {
                    unregister(dev, callbackPtr)
                    if isRunning(dev) { _ = stopDevice(dev) }
                }
            }
            devices.removeAll()
            // DECISION: we intentionally do not MTDeviceRelease the devices (the list owns them);
            // the process lives as long as the app, so this is safe for a hackathon build.
        }
    }
}
