// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import TabletCore

final class MouseOutput {
    private let source = CGEventSource(stateID: .privateState)
    private var previous: CGPoint?
    var eventsPosted = 0

    init() {
        source?.localEventsSuppressionInterval = 0
    }

    func post(_ actions: [PointerAction]) {
        for action in actions {
            let type: CGEventType
            let button: MouseButton
            let point: CGPoint
            let count: Int
            switch action {
            case let .move(p, dragging):
                point = p
                button = dragging ?? .left
                count = 0
                switch dragging {
                case .left: type = .leftMouseDragged
                case .right: type = .rightMouseDragged
                case .middle: type = .otherMouseDragged
                case nil: type = .mouseMoved
                }
            case let .down(b, p, c):
                point = p; button = b; count = c
                type = b == .left ? .leftMouseDown : b == .right ? .rightMouseDown : .otherMouseDown
            case let .up(b, p, c):
                point = p; button = b; count = c
                type = b == .left ? .leftMouseUp : b == .right ? .rightMouseUp : .otherMouseUp
            }
            guard let cgButton = CGMouseButton(rawValue: UInt32(button.rawValue)),
                  let event = CGEvent(mouseEventSource: source, mouseType: type,
                                      mouseCursorPosition: point, mouseButton: cgButton) else { continue }
            event.flags = CGEventSource.flagsState(.combinedSessionState)
            event.setIntegerValueField(.mouseEventClickState, value: Int64(count))
            if case .move = action {
                // Use the live cursor for the first movement after a pause/proximity loss.
                let old = previous ?? CGEvent(source: nil)?.location ?? point
                event.setIntegerValueField(.mouseEventDeltaX, value: Int64((point.x - old.x).rounded()))
                event.setIntegerValueField(.mouseEventDeltaY, value: Int64((point.y - old.y).rounded()))
            }
            event.post(tap: .cghidEventTap)
            previous = point
            eventsPosted += 1
        }
    }

    func resetPosition() { previous = nil }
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
