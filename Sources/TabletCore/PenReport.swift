// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// USB CTH-680 (056a:0303), vendor pen interface, 10-byte report 0x02.
/// Wire format cross-checked against Linux wacom_bpt_pen and OpenTabletDriver.
public struct PenReport: Equatable {
    public static let maxX = 21600
    public static let maxY = 13500
    public static let maxPressure = 1023

    public let inRange: Bool
    public let hasPosition: Bool
    public let ready: Bool
    public let x: Int
    public let y: Int
    public let pressure: Int
    public let tip: Bool
    public let button1: Bool
    public let button2: Bool
    public let eraser: Bool

    public var hasValidPosition: Bool {
        inRange && hasPosition && x <= Self.maxX && y <= Self.maxY
    }

    /// Quartz tablet pressure is linear in 0...1. Never paint with stale hover data.
    public var normalizedPressure: Double {
        hasValidPosition && tip ? Double(pressure) / Double(Self.maxPressure) : 0
    }

    public init?(bytes: [UInt8]) {
        guard bytes.count == 10, bytes[0] == 0x02 else { return nil }
        let flags = bytes[1]
        inRange = flags & 0x80 != 0
        hasPosition = flags & 0x40 != 0
        ready = flags & 0x20 != 0
        x = Int(bytes[2]) | Int(bytes[3]) << 8
        y = Int(bytes[4]) | Int(bytes[5]) << 8
        pressure = ready ? min(Int(bytes[6]) | Int(bytes[7]) << 8, Self.maxPressure) : 0
        tip = ready && flags & 0x01 != 0
        button1 = ready && flags & 0x02 != 0
        button2 = ready && flags & 0x04 != 0
        eraser = flags & 0x08 != 0
    }
}
