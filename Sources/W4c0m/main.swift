// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import IOKit.hid

setbuf(stdout, nil)
let arguments = Array(CommandLine.arguments.dropFirst())
let usage = """
W4c0m — Wacom Intuos CTH-680 USB driver (056a:0303)

  w4c0m                         Open the app
  w4c0m --run                   Absolute position and clicks (Ctrl-C to stop)
  w4c0m --raw                   Read raw reports without controlling the pointer
  w4c0m --diagnose              Show hardware, permissions and displays
  w4c0m --run --duration 10     Run for 10 seconds
  w4c0m --run --display ID      Select a display (see --diagnose)
  w4c0m --run --stretch         Use the full tablet without preserving proportions

Tip: left click. Button 1: right click. Button 2: middle click.
Allow Accessibility and Input Monitoring in macOS. No sudo required.
GPL-3.0-or-later. No warranty. See LICENSE.
"""
var mode = "gui"
var duration: Double?
var display: CGDirectDisplayID?
var preserveAspect = true
var index = 0
var specifiedMode = false
func fail(_ message: String) -> Never { log(message); exit(1) }
while index < arguments.count {
    let arg = arguments[index]
    switch arg {
    case "--help", "-h": print(usage); exit(0)
    case "--run", "--raw", "--diagnose":
        if specifiedMode { fail("Choose one mode: --run, --raw or --diagnose.") }
        specifiedMode = true; mode = String(arg.dropFirst(2))
    case "--stretch": preserveAspect = false
    case "--duration":
        index += 1
        guard index < arguments.count, let value = Double(arguments[index]), value.isFinite, value > 0 else {
            fail("--duration requires a positive number of seconds.")
        }
        duration = value
    case "--display":
        index += 1
        guard index < arguments.count, let value = UInt32(arguments[index]), DisplayInfo.all().contains(where: { $0.id == value }) else {
            fail("--display requires an active display ID (see --diagnose).")
        }
        display = value
    default: fail("Unknown option: \(arg)\n\(usage)")
    }
    index += 1
}
if mode == "gui" && (duration != nil || display != nil) { fail("Use --run with --duration or --display.") }

if mode == "diagnose" {
    print("W4c0m · \(ProcessInfo.processInfo.operatingSystemVersionString)")
    print(Permissions.current.diagnostic)
    let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
    IOHIDManagerSetDeviceMatching(manager, TabletDriver.matching)
    let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
    print("CTH-680 interfaces: \(devices.count)")
    for device in devices.sorted(by: { number($0, kIOHIDMaxInputReportSizeKey) < number($1, kIOHIDMaxInputReportSizeKey) }) {
        print(String(format: "  USB 056a:0303 · usage %04x:%04x · report %d bytes · location %08x",
                     number(device, kIOHIDPrimaryUsagePageKey), number(device, kIOHIDPrimaryUsageKey),
                     number(device, kIOHIDMaxInputReportSizeKey), number(device, kIOHIDLocationIDKey)))
    }
    for screen in DisplayInfo.all() {
        print("Display \(screen.id): \(screen.name), \(screen.bounds)\(screen.id == CGMainDisplayID() ? " (main)" : "")")
    }
    exit(devices.isEmpty ? 2 : 0)
}

let driver = TabletDriver(display: display, preserveAspect: preserveAspect)
var signalSources: [DispatchSourceSignal] = []
for sig in [SIGINT, SIGTERM] {
    signal(sig, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    source.setEventHandler {
        driver.stop()
        if mode == "gui" { NSApplication.shared.terminate(nil) }
        else { CFRunLoopStop(CFRunLoopGetMain()) }
    }
    source.resume()
    signalSources.append(source)
}
if mode == "gui" {
    let application = NSApplication.shared
    application.setActivationPolicy(.regular)
    let delegate = AppDelegate(driver: driver)
    application.delegate = delegate
    application.run()
    withExtendedLifetime(delegate) {}
} else {
    driver.raw = mode == "raw"
    do { try driver.start() } catch { fail(error.localizedDescription) }
    if let failure = driver.failure { fail(failure) }
    var timer: Timer?
    if let duration {
        timer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { _ in
            driver.stop()
            CFRunLoopStop(CFRunLoopGetMain())
        }
    }
    CFRunLoopRun()
    timer?.invalidate()
    log("Stopped: \(driver.packetCount) packets, \(driver.penReportCount) pen reports, \(driver.output.eventsPosted) pointer events posted.")
    if let failure = driver.failure { fail(failure) }
    if duration != nil && driver.penReportCount == 0 { fail("No pen reports received during this run.") }
}
withExtendedLifetime(signalSources) {}
