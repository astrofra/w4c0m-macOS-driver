// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise the real Quartz -> AppKit event conversion, without posting any input.
import AppKit
import TabletCore

var failures = 0
var checks = 0
func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    checks += 1
    if !condition() { failures += 1; print("FAIL: \(message)") }
}
func packet(flags: UInt8 = 0xe0, x: Int = 10800, pressure: Int = 0) -> PenReport {
    PenReport(bytes: [2, flags, UInt8(x & 255), UInt8(x >> 8), 0x5e, 0x1a,
                      UInt8(pressure & 255), UInt8(pressure >> 8), 20, 0])!
}
let engine = PointerEngine(mapping: ScreenMapping(bounds: CGRect(x: 0, y: 0, width: 1601, height: 1001), preserveAspect: false))
var events: [CGEvent] = []
let output = MouseOutput(eventSink: { events.append($0) })
var time: Double = 0
func send(_ report: PenReport) {
    events.removeAll()
    time += 0.01
    output.post(engine.process(report, time: time), report: report)
}
func isProximity(_ event: CGEvent) -> Bool {
    event.type == .tabletProximity || event.getIntegerValueField(.mouseEventSubtype) == 2
}
func pointerEvents() -> [CGEvent] { events.filter { !isProximity($0) } }

send(packet())
expect(events.count == 3 && events[0].type == .tabletProximity, "proximity arrives before the first pointer event")
expect(events[1].type == .mouseMoved && isProximity(events[1]), "also announce proximity through mouse subtype")
for event in events.prefix(2) {
    let appKit = NSEvent(cgEvent: event)!
    expect(appKit.isEnteringProximity && appKit.pointingDeviceType == .pen, "AppKit recognizes pen entry")
    expect(appKit.deviceID == Int(MouseOutput.deviceID), "AppKit proximity device ID is not truncated")
    expect(appKit.capabilityMask == Int(MouseOutput.capabilities), "AppKit receives pressure capabilities without unsupported tilt")
    expect(appKit.vendorID == 0x056a && appKit.vendorPointingDeviceType == 0x802, "AppKit receives Wacom stylus metadata")
}
expect(NSEvent(cgEvent: events.last!)?.subtype == .tabletPoint, "hover is a native tablet point")
expect(events.last!.getDoubleValueField(.tabletEventPointPressure) == 0, "hover has zero tablet pressure")

for pressure in [1, 128, 512, 1023] {
    send(packet(flags: 0xe1, pressure: pressure))
    expect(events.count == 1 && !isProximity(events[0]), "one pointer event per stationary pressure sample \(pressure)")
    let event = events[0]
    let native = NSEvent(cgEvent: event)!
    let expected = Double(pressure) / 1023
    expect(event.type == (pressure == 1 ? .leftMouseDown : .leftMouseDragged), "pressure sample uses down then drag")
    expect(native.subtype == .tabletPoint && native.deviceID == Int(MouseOutput.deviceID), "tablet sample identifies the announced stylus")
    // Quartz's tablet structure stores 16-bit pressure. NSEvent.pressure on
    // mouse drags uses the legacy 8-bit field on macOS 14.1; allow that quantization.
    expect(abs(event.getDoubleValueField(.tabletEventPointPressure) - expected) < 1.0 / 65535, "Quartz keeps tablet pressure precision")
    expect(abs(Double(native.pressure) - expected) <= 1.0 / 255, "AppKit exposes graduated pressure: got \(native.pressure), expected \(expected)")
    expect(abs(event.getDoubleValueField(.mouseEventPressure) - expected) <= 1.0 / 255, "legacy mouse pressure is also populated")
    expect(native.buttonMask.rawValue == 1, "tip bit is set")
    expect(event.getIntegerValueField(.mouseEventClickState) == 1, "click count survives stationary drag")
}

output.requestProximityAnnouncement()
send(packet(flags: 0xe1, pressure: 900))
expect(!events.contains(where: isProximity), "app activation cannot interrupt a stroke with proximity")
send(packet(pressure: 100))
expect(events.count == 1 && events[0].type == .leftMouseUp, "tip lift is only a mouse-up")
expect(NSEvent(cgEvent: events[0])?.pressure == 0 && NSEvent(cgEvent: events[0])?.buttonMask.rawValue == 0, "tip lift clears pressure and buttons")
send(packet())
expect(events.count == 2 && events.allSatisfy(isProximity), "capabilities are reannounced to a new app after the stroke")
send(packet())
expect(events.isEmpty, "no repeated proximity for unchanged hover")

send(packet(flags: 0xe7, pressure: 600))
expect(pointerEvents().map(\.type) == [.leftMouseDown, .rightMouseDown, .otherMouseDown], "all three buttons remain usable")
expect(pointerEvents().map { $0.getIntegerValueField(.tabletEventPointButtons) } == [1, 3, 7], "button mask follows each transition")
send(packet(flags: 0xe5, pressure: 600))
expect(events.count == 1 && events[0].type == .rightMouseUp, "barrel release preserves the held tip")
expect(abs(Double(NSEvent(cgEvent: events[0])!.pressure) - 600.0 / 1023) <= 1.0 / 255, "barrel release preserves tip pressure")

send(packet(flags: 0))
expect(events.map(\.type) == [.leftMouseUp, .otherMouseUp, .tabletProximity, .mouseMoved], "proximity loss releases buttons before exit")
expect(pointerEvents().allSatisfy { $0.getDoubleValueField(.tabletEventPointPressure) == 0 }, "safety releases have zero pressure")
expect(events.suffix(2).allSatisfy { !NSEvent(cgEvent: $0)!.isEnteringProximity }, "both proximity exits reach AppKit")
expect(!output.inProximity, "output leaves proximity")
send(packet(flags: 0))
expect(events.isEmpty, "repeated out-of-range reports emit nothing")

send(packet(flags: 0xe1, pressure: 300))
expect(events.prefix(2).allSatisfy(isProximity), "direct contact on reentry announces before mouse-down")
expect(pointerEvents().first!.getDoubleValueField(.tabletEventPointPressure) == 0, "pre-down move does not paint")
send(packet(flags: 0xe1, x: 65535, pressure: 800))
expect(events.first?.type == .leftMouseUp && !output.inProximity, "invalid coordinates release and leave proximity")

send(packet(flags: 0xe1, pressure: 700))
events.removeAll()
output.release(engine.releaseAll())
expect(events.map(\.type) == [.leftMouseUp, .tabletProximity, .mouseMoved], "stop/disconnect releases and announces exit")
expect(NSEvent(cgEvent: events[0])?.pressure == 0, "stop cannot leave pressure held")
events.removeAll()
output.release(engine.releaseAll())
expect(events.isEmpty, "cleanup is idempotent")

print("\(checks - failures)/\(checks) native output checks passed")
exit(failures == 0 ? 0 : 1)
