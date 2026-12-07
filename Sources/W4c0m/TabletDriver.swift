// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import IOKit.hid
import TabletCore

func log(_ message: String) { fputs(message + "\n", stderr) }
func hex(_ result: IOReturn) -> String { String(format: "0x%08x", result) }

enum DriverError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case let .message(s) = self { return s }; return nil }
}

/// A per-user advisory lock prevents the app and CLI from producing duplicate clicks.
final class InstanceLock {
    private let descriptor: Int32
    init() throws {
        let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("W4c0m", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let opened = open(directory.appendingPathComponent("driver.lock").path, O_CREAT | O_RDWR, 0o600)
        guard opened >= 0 else { throw DriverError.message("Could not create the driver lock.") }
        guard flock(opened, LOCK_EX | LOCK_NB) == 0 else {
            close(opened)
            throw DriverError.message("W4c0m is already running. Pause or quit the other instance.")
        }
        descriptor = opened
    }
    deinit { close(descriptor) }
}

private final class HIDConnection {
    let device: IOHIDDevice
    let isPen: Bool
    let location: Int
    let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 512)
    weak var owner: TabletDriver?
    var originalMode: [UInt8]?
    var changedMode = false

    init(device: IOHIDDevice, isPen: Bool, location: Int, owner: TabletDriver) {
        self.device = device; self.isPen = isPen; self.location = location; self.owner = owner
    }
    deinit { buffer.deallocate() }
}

final class TabletDriver {
    static let vendor = 0x056a
    static let product = 0x0303
    static let matching = [kIOHIDVendorIDKey: vendor, kIOHIDProductIDKey: product] as CFDictionary
    let engine: PointerEngine
    let output = MouseOutput()
    var raw = false
    var onStatus: (() -> Void)?
    private(set) var status = "Paused"
    private(set) var running = false
    private(set) var packetCount = 0
    private(set) var penReportCount = 0
    private(set) var lastReport: PenReport?
    private(set) var failure: String?
    var connected: Bool { connections.values.contains { $0.isPen } }
    private var manager: IOHIDManager?
    private var connections: [UInt64: HIDConnection] = [:]
    private var lock: InstanceLock?
    private var lastPacketTime = ProcessInfo.processInfo.systemUptime
    private var watchdog: Timer?
    private var selectedDisplay: CGDirectDisplayID?
    private var displayObserver: NSObjectProtocol?
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var activationObserver: NSObjectProtocol?

    init(display: CGDirectDisplayID? = nil, preserveAspect: Bool = true) {
        selectedDisplay = display
        engine = PointerEngine(mapping: ScreenMapping(bounds: CGDisplayBounds(display ?? CGMainDisplayID()),
                                                       preserveAspect: preserveAspect))
        engine.doubleClickInterval = NSEvent.doubleClickInterval
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.output.requestProximityAnnouncement() }
        displayObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refreshDisplay() }
        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.releaseButtons() }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self, self.running else { return }
            self.stop()
            do { try self.start() } catch { self.updateStatus(error.localizedDescription) }
        }
    }

    deinit {
        if let displayObserver { NotificationCenter.default.removeObserver(displayObserver) }
        if let sleepObserver { NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
    }

    func setDisplay(_ id: CGDirectDisplayID?) { selectedDisplay = id; refreshDisplay() }
    func setAspect(_ preserve: Bool) { releaseButtons(); engine.mapping.preserveAspect = preserve }

    private func refreshDisplay() {
        releaseButtons()
        let active = DisplayInfo.all().map(\.id)
        let id = selectedDisplay.flatMap { active.contains($0) ? $0 : nil } ?? CGMainDisplayID()
        engine.mapping.bounds = CGDisplayBounds(id)
        onStatus?()
    }

    func start() throws {
        guard !running else { return }
        if !raw {
            let permissions = Permissions.current
            guard permissions.postEvents else {
                throw DriverError.message("Accessibility access is required.")
            }
            guard permissions.readTablet else {
                throw DriverError.message("Input Monitoring access is required.")
            }
            lock = try InstanceLock()
        }
        let hidManager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
        manager = hidManager
        packetCount = 0; penReportCount = 0; lastReport = nil
        failure = nil
        running = true
        updateStatus("Waiting for tablet…")
        IOHIDManagerSetDeviceMatching(hidManager, Self.matching)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(hidManager, { context, result, _, device in
            guard let context, result == kIOReturnSuccess else { return }
            Unmanaged<TabletDriver>.fromOpaque(context).takeUnretainedValue().attach(device)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(hidManager, { context, _, _, device in
            guard let context else { return }
            Unmanaged<TabletDriver>.fromOpaque(context).takeUnretainedValue().detach(device)
        }, context)
        // Open selected interfaces individually, never the touch interface or other HID devices.
        IOHIDManagerScheduleWithRunLoop(hidManager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        if let devices = IOHIDManagerCopyDevices(hidManager) as? Set<IOHIDDevice> {
            // Seize the compatibility mouse first, before enabling the pen's absolute mode.
            for device in devices.sorted(by: { number($0, kIOHIDMaxInputReportSizeKey) < number($1, kIOHIDMaxInputReportSizeKey) }) {
                attach(device)
            }
        }
        guard running else { return }
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            // The pen streams continuously in range. Release after a stalled USB connection.
            if ProcessInfo.processInfo.systemUptime - self.lastPacketTime > 2, self.output.inProximity {
                self.releaseButtons()
                self.updateStatus("Pen data stopped. Buttons released.")
            }
            if !self.raw && !Permissions.current.ready {
                self.failConnection("Permission removed. Driver paused.")
            }
        }
        if let watchdog { RunLoop.main.add(watchdog, forMode: .common) }
    }

    func stop() {
        guard running else { return }
        running = false
        watchdog?.invalidate(); watchdog = nil
        releaseButtons()
        if let manager {
            IOHIDManagerRegisterDeviceMatchingCallback(manager, nil, nil)
            IOHIDManagerRegisterDeviceRemovalCallback(manager, nil, nil)
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        }
        for connection in connections.values { closeConnection(connection) }
        connections.removeAll()
        manager = nil
        lock = nil
        updateStatus("Paused")
    }

    func releaseButtons() {
        let actions = engine.releaseAll()
        if !raw { output.release(actions) }
    }

    private func attach(_ device: IOHIDDevice) {
        guard running else { return }
        let id = registryID(device)
        guard connections[id] == nil else { return }
        let page = number(device, kIOHIDPrimaryUsagePageKey)
        let size = number(device, kIOHIDMaxInputReportSizeKey)
        let isPen = page == 0xff0d && size == 10
        let isMouse = page == 1 && number(device, kIOHIDPrimaryUsageKey) == 2 && size == 4
        guard isPen || (isMouse && !raw) else { return }
        let location = number(device, kIOHIDLocationIDKey)
        if let existing = connections.values.first, existing.location != location {
            log("Additional CTH-680 ignored. Only one tablet is supported.")
            return
        }
        let result = IOHIDDeviceOpen(device, raw ? 0 : IOOptionBits(kIOHIDOptionsTypeSeizeDevice))
        guard result == kIOReturnSuccess else {
            failConnection("Could not open the \(isPen ? "pen" : "USB mouse") (\(hex(result))). Check permissions and close other tablet drivers.")
            return
        }
        let connection = HIDConnection(device: device, isPen: isPen, location: location, owner: self)
        connections[id] = connection
        guard isPen else { log("Compatibility mouse interface reserved."); return }

        if !raw {
            var mode: [UInt8] = [2, 0]
            var length = mode.count
            let getResult = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 2, &mode, &length)
            if getResult == kIOReturnSuccess && length == 2 && mode[0] == 2 { connection.originalMode = mode }
            if connection.originalMode != [2, 2] {
                let absoluteMode: [UInt8] = [2, 2]
                let setResult = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, 2, absoluteMode, absoluteMode.count)
                guard setResult == kIOReturnSuccess else {
                    failConnection("Could not enable absolute mode (\(hex(setResult))). Reconnect the tablet.")
                    return
                }
                connection.changedMode = true
                if connection.originalMode == nil { log("Could not read the initial USB mode. Unplug the tablet to reset it.") }
            }
        }
        IOHIDDeviceRegisterInputReportCallback(device, connection.buffer, 512, { context, result, _, type, reportID, bytes, length in
            guard let context else { return }
            let connection = Unmanaged<HIDConnection>.fromOpaque(context).takeUnretainedValue()
            guard let owner = connection.owner else { return }
            guard result == kIOReturnSuccess else {
                owner.releaseButtons()
                owner.updateStatus("USB read error: \(hex(result))")
                return
            }
            guard type == kIOHIDReportTypeInput, length > 0, length <= 512 else { return }
            owner.receive(Array(UnsafeBufferPointer(start: bytes, count: length)), reportID: reportID)
        }, Unmanaged.passUnretained(connection).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        lastPacketTime = ProcessInfo.processInfo.systemUptime
        updateStatus(raw ? "Reading raw data. Pointer control is off." : "Tablet connected. Waiting for pen…")
    }

    private func detach(_ device: IOHIDDevice) {
        guard let connection = connections.removeValue(forKey: registryID(device)) else { return }
        if connection.isPen { releaseButtons(); lastReport = nil }
        closeConnection(connection, removed: true)
        updateStatus(connected ? "Tablet connected" : "Tablet disconnected. Waiting to reconnect…")
    }

    private func closeConnection(_ connection: HIDConnection, removed: Bool = false) {
        if connection.isPen {
            IOHIDDeviceUnscheduleFromRunLoop(connection.device, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDDeviceRegisterInputReportCallback(connection.device, connection.buffer, 512, nil, nil)
            if !removed, connection.changedMode, let mode = connection.originalMode {
                let result = IOHIDDeviceSetReport(connection.device, kIOHIDReportTypeFeature, 2, mode, mode.count)
                if result != kIOReturnSuccess { log("USB mode restore failed: \(hex(result)). Reconnect the tablet if needed.") }
            }
        }
        IOHIDDeviceClose(connection.device, 0)
    }

    private func receive(_ bytes: [UInt8], reportID: UInt32) {
        guard running else { return }
        packetCount += 1
        if raw { print(bytes.map { String(format: "%02x", $0) }.joined(separator: " ")) }
        guard reportID == 2, let report = PenReport(bytes: bytes) else { return }
        penReportCount += 1
        lastPacketTime = ProcessInfo.processInfo.systemUptime
        lastReport = report
        if !raw {
            output.post(engine.process(report, time: lastPacketTime), report: report)
        }
        if penReportCount == 1 { updateStatus(raw ? "Receiving pen data" : "Active") }
    }

    private func updateStatus(_ text: String) { status = text; log(text); onStatus?() }

    private func failConnection(_ text: String) {
        stop()
        failure = text
        updateStatus(text)
    }
}

func number(_ device: IOHIDDevice, _ key: String) -> Int {
    (IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber)?.intValue ?? 0
}

func registryID(_ device: IOHIDDevice) -> UInt64 {
    var id: UInt64 = 0
    IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(device), &id)
    return id
}
