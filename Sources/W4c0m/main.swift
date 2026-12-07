// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import IOKit.hid

setbuf(stdout, nil)
let arguments = Array(CommandLine.arguments.dropFirst())
let usage = """
W4c0m — pilote minimal pour Wacom Intuos CTH-680 USB (056a:0303)

  w4c0m                         Application avec fenêtre et menu
  w4c0m --run                   Position absolue + clics (Ctrl-C pour arrêter)
  w4c0m --raw                   Paquets bruts, sans injection ni changement de mode USB
  w4c0m --diagnose              Matériel, autorisations, écrans (aucun changement)
  w4c0m --run --duration 10     Essai de 10 secondes
  w4c0m --run --display ID      Choisir un écran (ID donné par --diagnose)
  w4c0m --run --stretch         Utiliser toute la tablette, sans garder les proportions

Pointe = gauche ; bouton 1 = droit ; bouton 2 = milieu.
Sans sudo. Autoriser Accessibilité et Surveillance de l’entrée dans macOS.
Licence GPL-3.0-or-later ; aucune garantie. Voir LICENSE.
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
        if specifiedMode { fail("Choisis un seul mode : --run, --raw ou --diagnose.") }
        specifiedMode = true; mode = String(arg.dropFirst(2))
    case "--stretch": preserveAspect = false
    case "--duration":
        index += 1
        guard index < arguments.count, let value = Double(arguments[index]), value.isFinite, value > 0 else {
            fail("--duration attend un nombre de secondes positif.")
        }
        duration = value
    case "--display":
        index += 1
        guard index < arguments.count, let value = UInt32(arguments[index]), DisplayInfo.all().contains(where: { $0.id == value }) else {
            fail("--display attend l’identifiant d’un écran actif (voir --diagnose).")
        }
        display = value
    default: fail("Option inconnue : \(arg)\n\(usage)")
    }
    index += 1
}
if mode == "gui" && (duration != nil || display != nil) { fail("Utilise --run avec --duration ou --display.") }

if mode == "diagnose" {
    print("W4c0m · \(ProcessInfo.processInfo.operatingSystemVersionString)")
    print(Permissions.current.diagnostic)
    let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
    IOHIDManagerSetDeviceMatching(manager, TabletDriver.matching)
    let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
    print("Interfaces CTH-680 : \(devices.count)")
    for device in devices.sorted(by: { number($0, kIOHIDMaxInputReportSizeKey) < number($1, kIOHIDMaxInputReportSizeKey) }) {
        print(String(format: "  USB 056a:0303 · usage %04x:%04x · rapport %d octets · emplacement %08x",
                     number(device, kIOHIDPrimaryUsagePageKey), number(device, kIOHIDPrimaryUsageKey),
                     number(device, kIOHIDMaxInputReportSizeKey), number(device, kIOHIDLocationIDKey)))
    }
    for screen in DisplayInfo.all() {
        print("Écran \(screen.id) : \(screen.name), \(screen.bounds)\(screen.id == CGMainDisplayID() ? " (principal)" : "")")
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
    log("Fin : \(driver.packetCount) paquets, \(driver.penReportCount) rapports stylet, \(driver.output.eventsPosted) événements souris émis.")
    if let failure = driver.failure { fail(failure) }
    if duration != nil && driver.penReportCount == 0 { fail("Aucun rapport du stylet reçu pendant l’essai.") }
}
withExtendedLifetime(signalSources) {}
