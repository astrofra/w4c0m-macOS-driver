// SPDX-License-Identifier: GPL-3.0-or-later
// No XCTest dependency: runs with Apple's Command Line Tools alone.
import Foundation
import CoreGraphics
import TabletCore

var failures = 0
var checks = 0
func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    checks += 1
    if !condition() { failures += 1; print("FAIL: \(message)") }
}
func packet(flags: UInt8 = 0xe0, x: Int = 10800, y: Int = 6750, pressure: Int = 0) -> PenReport {
    PenReport(bytes: [2, flags, UInt8(x & 255), UInt8((x >> 8) & 255),
                      UInt8(y & 255), UInt8((y >> 8) & 255),
                      UInt8(pressure & 255), UInt8((pressure >> 8) & 255), 20, 0])!
}
func engine() -> PointerEngine {
    PointerEngine(mapping: ScreenMapping(bounds: CGRect(x: 0, y: 0, width: 1601, height: 1001), preserveAspect: false))
}
func downs(_ actions: [PointerAction]) -> [MouseButton] {
    actions.compactMap { if case let .down(button, _, _) = $0 { return button }; return nil }
}
func ups(_ actions: [PointerAction]) -> [MouseButton] {
    actions.compactMap { if case let .up(button, _, _) = $0 { return button }; return nil }
}

// First real packet observed on the user's USB tablet, before any mode change.
let captured: [UInt8] = [0x02, 0xe0, 0x29, 0x3a, 0x57, 0x11, 0x00, 0x00, 0x2c, 0x00]
let report = PenReport(bytes: captured)!
expect(report.x == 14889 && report.y == 4439, "captured USB report: little-endian coordinates")
expect(report.inRange && report.hasPosition && report.ready && !report.tip, "captured hover flags")
for length in 0..<10 { expect(PenReport(bytes: Array(captured.prefix(length))) == nil, "truncated report \(length)") }
expect(PenReport(bytes: captured + [0]) == nil, "reject unexpected packet size")
expect(PenReport(bytes: [0xc0] + captured.dropFirst()) == nil, "ignore status report, not a pen")
let buttons = packet(flags: 0xe7, pressure: 1023)
expect(buttons.tip && buttons.button1 && buttons.button2 && buttons.pressure == 1023, "all three switches and full pressure")
let notReady = packet(flags: 0xc7, pressure: 1023)
expect(!notReady.tip && !notReady.button1 && !notReady.button2 && notReady.pressure == 0, "ignore stale switches when not ready")
expect(packet(flags: 0xe8).eraser && !packet(flags: 0xe8).tip, "eraser is detected during hover")
expect(packet(flags: 0xe9, pressure: 600).eraser && packet(flags: 0xe9, pressure: 600).tip, "eraser contact uses the tip switch")
expect(!packet(flags: 0xe1).eraser, "ordinary pen contact is not eraser")
expect(packet(flags: 0xe9, pressure: 1023).normalizedPressure == 1, "eraser has the same pressure range")

let map = ScreenMapping(bounds: CGRect(x: -1600, y: -200, width: 1600, height: 1000), preserveAspect: false)
expect(map.point(x: 0, y: 0) == CGPoint(x: -1600, y: -200), "negative-origin monitor top-left")
expect(map.point(x: 21600, y: 13500) == CGPoint(x: -1, y: 799), "right/bottom edge stays on target monitor")
expect(map.point(x: -200, y: 20000) == CGPoint(x: -1600, y: 799), "mapping clamps outside coordinates")
let wide = ScreenMapping(bounds: CGRect(x: 0, y: 0, width: 1920, height: 1080))
expect(wide.point(x: 10800, y: 6750) == CGPoint(x: 959.5, y: 539.5), "aspect crop stays centered")
expect(wide.point(x: 0, y: 675) == .zero, "wide display crops top/bottom of tablet")
let portrait = ScreenMapping(bounds: CGRect(x: 0, y: 0, width: 901, height: 1441))
expect(portrait.point(x: 10800, y: 6750) == CGPoint(x: 450, y: 720), "portrait display mapping")

let pointer = engine()
let hover = pointer.process(packet(), time: 0)
expect(hover == [.move(CGPoint(x: 800, y: 500), dragging: nil)], "hover moves absolutely, no click")
expect(pointer.process(packet(), time: 0.1).isEmpty, "stationary hover creates no redundant events")
let down = pointer.process(packet(flags: 0xe1, pressure: 1), time: 1)
expect(downs(down) == [.left], "tip creates one left down")
expect(pointer.process(packet(flags: 0xe1, pressure: 1), time: 1.1).isEmpty, "unchanged held tip is not repeated")
let drag = pointer.process(packet(flags: 0xe1, x: 12000), time: 1.2)
expect(drag.contains { if case .move(_, dragging: .left) = $0 { return true }; return false }, "tip movement creates a left drag")
expect(ups(pointer.process(packet(x: 12000), time: 1.3)) == [.left], "tip lift releases once")
expect(pointer.process(packet(x: 12000), time: 1.4).isEmpty, "no duplicate up")

let side = engine()
expect(downs(side.process(packet(flags: 0xe6), time: 1)) == [.right, .middle], "both barrel buttons work in hover")
expect(ups(side.process(packet(flags: 0xe4), time: 1.1)) == [.right], "one button release keeps the other held")
expect(side.held == [.middle], "middle remains held")
expect(ups(side.process(packet(flags: 0), time: 1.2)) == [.middle], "proximity loss releases at last position")
expect(side.position == nil, "proximity loss does not warp to zero")

let release = engine()
_ = release.process(packet(flags: 0xe7), time: 1)
expect(ups(release.releaseAll()) == [.left, .right, .middle], "disconnect/stop releases every held button")
expect(release.releaseAll().isEmpty, "repeated cleanup emits nothing")
_ = release.process(packet(flags: 0xe1), time: 2)
expect(ups(release.process(packet(flags: 0xe1, x: 65535), time: 2.1)) == [.left], "corrupt coordinate releases without teleporting")

let doubleClick = engine()
let first = doubleClick.process(packet(flags: 0xe1), time: 1)
_ = doubleClick.process(packet(), time: 1.1)
let second = doubleClick.process(packet(flags: 0xe1), time: 1.2)
expect(first.contains(.down(.left, CGPoint(x: 800, y: 500), clickCount: 1)), "first click count")
expect(second.contains(.down(.left, CGPoint(x: 800, y: 500), clickCount: 2)), "double click count")
_ = doubleClick.process(packet(), time: 1.3)
let later = doubleClick.process(packet(flags: 0xe1), time: 3)
expect(later.contains(.down(.left, CGPoint(x: 800, y: 500), clickCount: 1)), "late click resets count")
_ = doubleClick.process(packet(flags: 0xe1, x: 15000), time: 3.1)
_ = doubleClick.process(packet(), time: 3.2)
let afterDrag = doubleClick.process(packet(flags: 0xe1), time: 3.3)
expect(afterDrag.contains(.down(.left, CGPoint(x: 800, y: 500), clickCount: 1)), "drag invalidates double-click candidate")

let pressurePointer = engine()
_ = pressurePointer.process(packet(flags: 0xe1, pressure: 64), time: 0)
let stationary = pressurePointer.process(packet(flags: 0xe1, pressure: 800), time: 0.1)
expect(stationary == [.move(CGPoint(x: 800, y: 500), dragging: .left)], "pressure-only change emits a stationary drag")
expect(pressurePointer.process(packet(flags: 0xe1, pressure: 800), time: 0.2).isEmpty, "identical pressure does not duplicate a drag")
expect(pressurePointer.process(packet(pressure: 100), time: 0.3) == [.up(.left, CGPoint(x: 800, y: 500), clickCount: 1)], "tip lift sends only up, with no pressure drag")
expect(packet(pressure: 1023).normalizedPressure == 0, "stale pressure in hover is zero")
expect(packet(flags: 0xe1, pressure: 1023).normalizedPressure == 1, "maximum pressure normalizes to one")
expect(packet(flags: 0xe1, pressure: 65535).normalizedPressure == 1, "malformed pressure clamps to one")
expect(abs(packet(flags: 0xe1, pressure: 512).normalizedPressure - 512.0 / 1023) < 0.000001, "pressure remains linear")
expect(packet(flags: 0xc1, pressure: 800).normalizedPressure == 0, "not-ready pen has zero pressure")
expect(packet(flags: 0x61, pressure: 800).normalizedPressure == 0, "out-of-range pen has zero pressure")
expect(packet(flags: 0xe1, x: 65535, pressure: 800).normalizedPressure == 0, "invalid coordinates have zero pressure")

print("\(checks - failures)/\(checks) checks passed")
exit(failures == 0 ? 0 : 1)
