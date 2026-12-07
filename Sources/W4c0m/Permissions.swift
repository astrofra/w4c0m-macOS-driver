// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import ApplicationServices
import IOKit.hidsystem

/// Query the APIs used by each part of the driver, without prompting during polling.
struct Permissions: Equatable {
    let accessibility: Bool
    let postEvents: Bool
    let readTablet: Bool
    var ready: Bool { postEvents && readTablet }

    static var current: Permissions {
        Permissions(accessibility: AXIsProcessTrusted(),
                    postEvents: CGPreflightPostEventAccess(),
                    readTablet: IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted)
    }

    static func requestAccessibility() {
        // This is the documented Accessibility enrollment API. Its prompt is asynchronous;
        // it does not mean access was granted. Keep CG's posting check as the execution gate.
        if !AXIsProcessTrusted() {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        } else if !CGPreflightPostEventAccess() {
            _ = CGRequestPostEventAccess()
        }
        openPrivacy("Privacy_Accessibility")
    }

    static func requestTablet() {
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        openPrivacy("Privacy_ListenEvent")
    }

    private static func openPrivacy(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    var diagnostic: String {
        "Accessibilité=\(accessibility), émission souris=\(postEvents), lecture HID=\(readTablet)"
    }
}
