// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import CoreGraphics

public enum MouseButton: Int, CaseIterable {
    case left = 0, right = 1, middle = 2
}

public enum PointerAction: Equatable {
    case move(CGPoint, dragging: MouseButton?)
    case down(MouseButton, CGPoint, clickCount: Int)
    case up(MouseButton, CGPoint, clickCount: Int)
}

public struct ScreenMapping {
    public var bounds: CGRect
    public var preserveAspect: Bool

    public init(bounds: CGRect, preserveAspect: Bool = true) {
        self.bounds = bounds
        self.preserveAspect = preserveAspect
    }

    public func point(x: Int, y: Int) -> CGPoint {
        var width = Double(PenReport.maxX)
        var height = Double(PenReport.maxY)
        if preserveAspect && bounds.width > 0 && bounds.height > 0 {
            let ratio = bounds.width / bounds.height
            if width / height > ratio { width = height * ratio }
            else { height = width / ratio }
        }
        let nx = min(1, max(0, (Double(x) - (Double(PenReport.maxX) - width) / 2) / width))
        let ny = min(1, max(0, (Double(y) - (Double(PenReport.maxY) - height) / 2) / height))
        // Quartz uses logical screen coordinates, top-left origin, including Retina.
        // Stay inside the selected display at its right/bottom edges.
        return CGPoint(x: bounds.minX + nx * max(0, bounds.width - 1),
                       y: bounds.minY + ny * max(0, bounds.height - 1))
    }
}

/// Pure state machine: no OS event injection. Tested with actual-format packets.
public final class PointerEngine {
    public var mapping: ScreenMapping
    public var doubleClickInterval: TimeInterval = 0.5
    public private(set) var position: CGPoint?
    public private(set) var held: Set<MouseButton> = []
    private struct Click {
        var time: TimeInterval
        var point: CGPoint
        var count: Int
    }
    private var clicks: [MouseButton: Click] = [:]
    private var counts: [MouseButton: Int] = [:]
    private var previousPressure: Double = 0

    public init(mapping: ScreenMapping) { self.mapping = mapping }

    public func process(_ report: PenReport, time: TimeInterval) -> [PointerAction] {
        // Invalid coordinates must not teleport the pointer or leave a click stuck.
        guard report.hasValidPosition else { return releaseAll() }
        let point = mapping.point(x: report.x, y: report.y)
        var desired: Set<MouseButton> = []
        if report.tip { desired.insert(.left) }
        if report.button1 { desired.insert(.right) }
        if report.button2 { desired.insert(.middle) }
        var actions: [PointerAction] = []
        for button in MouseButton.allCases {
            if let click = clicks[button], distance(click.point, point) > 4 {
                clicks.removeValue(forKey: button)
            }
        }
        // A stationary pen can still change brush size/opacity. A button transition
        // already carries that pressure, so do not add a drag before its down/up.
        let pressureChanged = report.normalizedPressure != previousPressure && desired == held
        if position != point || pressureChanged {
            let drag = MouseButton.allCases.first { held.contains($0) }
            actions.append(.move(point, dragging: drag))
        }
        position = point
        for button in MouseButton.allCases where held.contains(button) && !desired.contains(button) {
            actions.append(.up(button, point, clickCount: counts[button] ?? 1))
        }
        for button in MouseButton.allCases where desired.contains(button) && !held.contains(button) {
            var count = 1
            if let click = clicks[button], time >= click.time,
               time - click.time <= doubleClickInterval, distance(click.point, point) <= 4 {
                count = click.count + 1
            }
            clicks[button] = Click(time: time, point: point, count: count)
            counts[button] = count
            actions.append(.down(button, point, clickCount: count))
        }
        held = desired
        previousPressure = report.normalizedPressure
        return actions
    }

    public func releaseAll() -> [PointerAction] {
        let actions = MouseButton.allCases.compactMap { button -> PointerAction? in
            guard held.contains(button), let point = position else { return nil }
            return .up(button, point, clickCount: counts[button] ?? 1)
        }
        held.removeAll()
        // Retain click history across ordinary tip lifts, but clear it on proximity loss.
        clicks.removeAll()
        counts.removeAll()
        position = nil
        previousPressure = 0
        return actions
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> Double {
        hypot(a.x - b.x, a.y - b.y)
    }
}
