// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import TabletCore

final class MouseOutput {
    // NXTabletPointData.deviceID is only 16 bits. Keep the same nonzero identity
    // in point and proximity events so Adobe can associate pressure capabilities.
    static let deviceID: Int64 = 0x5743
    // IOLLEvent.h: device ID, absolute X/Y, buttons and pressure. CTH-680 has no tilt.
    static let capabilities: Int64 = 0x001 | 0x002 | 0x004 | 0x040 | 0x400
    private let source = CGEventSource(stateID: .privateState)
    private let eventSink: (CGEvent) -> Void
    private var previous: CGPoint?
    private var lastReport: PenReport?
    private var buttons: Int64 = 0
    private var clickCounts: [MouseButton: Int] = [:]
    private var needsProximityAnnouncement = false
    private var isEraser = false
    private(set) var inProximity = false
    private(set) var eventsPosted = 0

    init(eventSink: @escaping (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }) {
        self.eventSink = eventSink
        source?.localEventsSuppressionInterval = 0
    }

    func requestProximityAnnouncement() { needsProximityAnnouncement = true }

    func process(_ report: PenReport, engine: PointerEngine, time: TimeInterval) {
        // A tool flip normally includes an out-of-range report, but do not rely
        // on receiving it. End the old tool's stroke before announcing the new
        // end of the pen, and clear click history so it cannot become a double-click.
        if inProximity && report.hasValidPosition && isEraser != report.eraser {
            release(engine.releaseAll())
        }
        post(engine.process(report, time: time), report: report)
    }

    private func post(_ actions: [PointerAction], report: PenReport) {
        guard report.hasValidPosition else { release(actions); return }
        autoreleasepool {
            lastReport = report
            // New applications need the capabilities even when the pen never
            // left the tablet. Defer until outside a stroke, never on a mouse-up.
            let isRelease = actions.contains { if case .up = $0 { return true }; return false }
            if !inProximity || (needsProximityAnnouncement && buttons == 0 && !isRelease) {
                let point = actions.first.map { action -> CGPoint in
                    switch action {
                    case let .move(p, _), let .down(_, p, _), let .up(_, p, _): return p
                    }
                } ?? previous ?? CGEvent(source: nil)?.location ?? .zero
                isEraser = report.eraser
                postProximity(entering: true, at: point)
                inProximity = true
                needsProximityAnnouncement = false
            }
            postMouse(actions, pressure: report.normalizedPressure)
        }
    }

    /// End the stroke before leaving proximity, including on stop or USB loss.
    func release(_ actions: [PointerAction]) {
        autoreleasepool {
            postMouse(actions, pressure: 0)
            if inProximity {
                // The user may have moved a physical mouse since the last packet.
                let point = CGEvent(source: nil)?.location ?? previous ?? .zero
                postProximity(entering: false, at: point)
            }
            inProximity = false
            isEraser = false
            needsProximityAnnouncement = false
            previous = nil
            lastReport = nil
            buttons = 0
            clickCounts.removeAll()
        }
    }

    private func postProximity(entering: Bool, at point: CGPoint) {
        // Send both native proximity and its mouse subtype: AppKit/Adobe clients
        // can consume either. Use fresh events: tablet fields share a C union.
        for type: CGEventType in [.tabletProximity, .mouseMoved] {
            guard let event = CGEvent(mouseEventSource: source, mouseType: .mouseMoved,
                                      mouseCursorPosition: point, mouseButton: .left) else { continue }
            event.type = type
            if type == .mouseMoved {
                event.setIntegerValueField(.mouseEventSubtype, value: Int64(CGEventMouseSubtype.tabletProximity.rawValue))
            }
            event.flags = CGEventSource.flagsState(.combinedSessionState)
            event.setIntegerValueField(.tabletProximityEventEnterProximity, value: entering ? 1 : 0)
            // NX_TABLET_POINTER_PEN / NX_TABLET_POINTER_ERASER. The physical
            // stylus identity stays the same; proximity selects which end is active.
            event.setIntegerValueField(.tabletProximityEventPointerType, value: isEraser ? 3 : 1)
            event.setIntegerValueField(.tabletProximityEventCapabilityMask, value: Self.capabilities)
            event.setIntegerValueField(.tabletProximityEventDeviceID, value: Self.deviceID)
            event.setIntegerValueField(.tabletProximityEventSystemTabletID, value: Self.deviceID)
            event.setIntegerValueField(.tabletProximityEventVendorID, value: 0x056a)
            event.setIntegerValueField(.tabletProximityEventTabletID, value: 0x0303)
            event.setIntegerValueField(.tabletProximityEventPointerID, value: 1)
            event.setIntegerValueField(.tabletProximityEventVendorPointerType, value: 0x802) // Wacom general stylus
            emit(event)
        }
    }

    private func postMouse(_ actions: [PointerAction], pressure: Double) {
        for action in actions {
            let type: CGEventType
            let button: MouseButton
            let point: CGPoint
            let count: Int
            switch action {
            case let .move(p, dragging):
                point = p
                button = dragging ?? .left
                count = dragging.flatMap { clickCounts[$0] } ?? 0
                switch dragging {
                case .left: type = .leftMouseDragged
                case .right: type = .rightMouseDragged
                case .middle: type = .otherMouseDragged
                case nil: type = .mouseMoved
                }
            case let .down(b, p, c):
                point = p; button = b; count = c
                buttons |= 1 << b.rawValue
                clickCounts[b] = c
                type = b == .left ? .leftMouseDown : b == .right ? .rightMouseDown : .otherMouseDown
            case let .up(b, p, c):
                point = p; button = b; count = c
                buttons &= ~(1 << b.rawValue)
                clickCounts.removeValue(forKey: b)
                type = b == .left ? .leftMouseUp : b == .right ? .rightMouseUp : .otherMouseUp
            }
            guard let cgButton = CGMouseButton(rawValue: UInt32(button.rawValue)),
                  let event = CGEvent(mouseEventSource: source, mouseType: type,
                                      mouseCursorPosition: point, mouseButton: cgButton) else { continue }
            event.flags = CGEventSource.flagsState(.combinedSessionState)
            event.setIntegerValueField(.mouseEventClickState, value: Int64(count))
            // The subtype MUST be set before the tablet fields. Setting pressure
            // alone produces ordinary mouse input in Photoshop.
            event.setIntegerValueField(.mouseEventSubtype, value: Int64(CGEventMouseSubtype.tabletPoint.rawValue))
            event.setIntegerValueField(.tabletEventDeviceID, value: Self.deviceID)
            event.setIntegerValueField(.tabletEventPointButtons, value: buttons)
            event.setIntegerValueField(.tabletEventPointX, value: Int64(lastReport?.x ?? 0))
            event.setIntegerValueField(.tabletEventPointY, value: Int64(lastReport?.y ?? 0))
            let tipPressure = buttons & 1 != 0 ? pressure : 0
            event.setDoubleValueField(.mouseEventPressure, value: tipPressure)
            event.setDoubleValueField(.tabletEventPointPressure, value: tipPressure)
            if case .move = action {
                // Use the live cursor for the first movement after a pause/proximity loss.
                let old = previous ?? CGEvent(source: nil)?.location ?? point
                event.setIntegerValueField(.mouseEventDeltaX, value: Int64((point.x - old.x).rounded()))
                event.setIntegerValueField(.mouseEventDeltaY, value: Int64((point.y - old.y).rounded()))
            }
            emit(event)
            previous = point
        }
    }

    private func emit(_ event: CGEvent) {
        eventSink(event)
        eventsPosted += 1
    }
}

struct DisplayInfo {
    let id: CGDirectDisplayID
    let name: String
    let bounds: CGRect

    static func all() -> [DisplayInfo] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map { id in
            let screen = NSScreen.screens.first {
                ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
            }
            return DisplayInfo(id: id, name: screen?.localizedName ?? "Display \(id)", bounds: CGDisplayBounds(id))
        }
    }
}
