// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let driver: TabletDriver
    private var window: NSWindow!
    private var statusItem: NSStatusItem!
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private let accessLabel = NSTextField(labelWithString: "")
    private let permissionNote = NSTextField(wrappingLabelWithString: "Allow W4c0m in both privacy settings, then restart the app. Use + to add it if it is missing.")
    private let toggleButton = NSButton(title: "Start", target: nil, action: nil)
    private let displayPicker = NSPopUpButton(frame: .zero, pullsDown: false)
    private let aspectButton = NSButton(checkboxWithTitle: "Keep proportions", target: nil, action: nil)
    private var refreshTimer: Timer?
    private var displayIDs: [CGDirectDisplayID?] = []
    private var lastPermissions: Permissions?
    private var setupMessage: String?
    private var startWhenAuthorized = false

    init(driver: TabletDriver) { self.driver = driver }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let iconURL = Bundle.main.url(forResource: "W4c0m", withExtension: "icns"),
           let icon = NSImage(contentsOf: iconURL) {
            NSApplication.shared.applicationIconImage = icon
        }
        buildMenu()
        buildWindow()
        driver.onStatus = { [weak self] in self?.refresh() }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.refresh() }
        showWindow()
        log("Application: \(Bundle.main.bundlePath)")
        // Starting explicitly guides the user through missing permissions; polling never prompts.
        if Permissions.current.ready { start() }
        refresh()
    }

    private func buildMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Show W4c0m", action: #selector(showWindow), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Start / Pause", action: #selector(toggle), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit W4c0m", action: #selector(quit), keyEquivalent: "q").target = self
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "W4c0m"
        statusItem.menu = menu

        let main = NSMenu()
        let appMenuItem = NSMenuItem()
        main.addItem(appMenuItem)
        appMenuItem.submenu = menu.copy() as? NSMenu
        NSApplication.shared.mainMenu = main
    }

    private func buildWindow() {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 480),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "W4c0m"
        window.isReleasedWhenClosed = false
        window.center()
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        window.contentView?.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: window.contentView!.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: window.contentView!.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: window.contentView!.topAnchor, constant: 24)
        ])
        let header = NSStackView()
        header.spacing = 16
        header.alignment = .centerY
        let icon = NSImageView()
        icon.image = NSApplication.shared.applicationIconImage
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityLabel("W4c0m app icon")
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 64),
            icon.heightAnchor.constraint(equalToConstant: 64)
        ])
        header.addArrangedSubview(icon)
        let heading = NSStackView()
        heading.orientation = .vertical
        heading.alignment = .leading
        heading.spacing = 4
        let title = NSTextField(labelWithString: "W4c0m")
        title.font = .systemFont(ofSize: 22, weight: .semibold)
        heading.addArrangedSubview(title)
        let subtitle = NSTextField(labelWithString: "Intuos CTH-680 · USB")
        subtitle.textColor = .secondaryLabelColor
        heading.addArrangedSubview(subtitle)
        header.addArrangedSubview(heading)
        stack.addArrangedSubview(header)
        statusLabel.font = .systemFont(ofSize: 13, weight: .medium)
        statusLabel.preferredMaxLayoutWidth = 532
        stack.addArrangedSubview(statusLabel)
        stack.addArrangedSubview(NSTextField(labelWithString: "Tip: left click · Button 1: right click · Button 2: middle click"))

        let displayRow = NSStackView()
        displayRow.spacing = 10
        displayRow.addArrangedSubview(NSTextField(labelWithString: "Display"))
        displayPicker.target = self; displayPicker.action = #selector(changeDisplay)
        displayRow.addArrangedSubview(displayPicker)
        stack.addArrangedSubview(displayRow)
        populateDisplays()
        aspectButton.state = driver.engine.mapping.preserveAspect ? .on : .off
        aspectButton.target = self; aspectButton.action = #selector(changeAspect)
        aspectButton.toolTip = "Use a centered tablet area to match the display."
        stack.addArrangedSubview(aspectButton)

        accessLabel.font = .systemFont(ofSize: 12)
        stack.addArrangedSubview(accessLabel)
        let permissionRow = NSStackView()
        permissionRow.spacing = 8
        permissionRow.addArrangedSubview(NSButton(title: "Accessibility…", target: self, action: #selector(allowAccessibility)))
        permissionRow.addArrangedSubview(NSButton(title: "Input Monitoring…", target: self, action: #selector(allowInput)))
        permissionRow.addArrangedSubview(NSButton(title: "Show App", target: self, action: #selector(revealApp)))
        stack.addArrangedSubview(permissionRow)
        let actionRow = NSStackView()
        actionRow.spacing = 12
        toggleButton.target = self; toggleButton.action = #selector(toggle)
        toggleButton.bezelStyle = .rounded
        actionRow.addArrangedSubview(toggleButton)
        actionRow.addArrangedSubview(NSButton(title: "Restart App", target: self, action: #selector(relaunch)))
        actionRow.addArrangedSubview(NSButton(title: "Quit", target: self, action: #selector(quit)))
        stack.addArrangedSubview(actionRow)
        permissionNote.font = .systemFont(ofSize: 11)
        permissionNote.textColor = .secondaryLabelColor
        permissionNote.preferredMaxLayoutWidth = 532
        stack.addArrangedSubview(permissionNote)
        let footer = NSTextField(labelWithString: "Closing this window keeps the driver running in the menu bar.")
        footer.font = .systemFont(ofSize: 11)
        footer.textColor = .secondaryLabelColor
        stack.addArrangedSubview(footer)
    }

    private func populateDisplays() {
        let displays = DisplayInfo.all()
        let ids: [CGDirectDisplayID?] = [nil] + displays.map { Optional($0.id) }
        guard ids != displayIDs else { return }
        let oldIndex = displayPicker.indexOfSelectedItem
        let selected = displayIDs.indices.contains(oldIndex) ? displayIDs[oldIndex] : nil
        displayIDs = ids
        displayPicker.removeAllItems()
        displayPicker.addItem(withTitle: "Main display (automatic)")
        for display in displays {
            displayPicker.addItem(withTitle: "\(display.name) — \(Int(display.bounds.width)) × \(Int(display.bounds.height))")
        }
        displayPicker.selectItem(at: displayIDs.firstIndex(of: selected) ?? 0)
    }

    private func refresh() {
        guard window != nil else { return }
        let permissions = Permissions.current
        if permissions != lastPermissions {
            log("Permissions: \(permissions.diagnostic)")
            lastPermissions = permissions
        }
        if startWhenAuthorized && permissions.ready && !driver.running {
            startWhenAuthorized = false
            start()
            return
        }
        if driver.running { statusLabel.stringValue = driver.status }
        else if let setupMessage { statusLabel.stringValue = setupMessage }
        else if !permissions.ready { statusLabel.stringValue = "Permissions required" }
        else { statusLabel.stringValue = driver.status }
        toggleButton.title = driver.running ? "Pause" : permissions.ready ? "Start" : "Set Up…"
        statusItem.button?.title = driver.running && driver.connected ? "W4c0m ●" : "W4c0m"
        let accessibility = permissions.postEvents ? "Allowed" : permissions.accessibility ? "Restart required" : "Required"
        accessLabel.stringValue = "Accessibility: \(accessibility) · Input Monitoring: \(permissions.readTablet ? "Allowed" : "Required")"
        permissionNote.isHidden = permissions.ready
        populateDisplays()
    }

    private func start() {
        let permissions = Permissions.current
        if !permissions.postEvents { allowAccessibility(); return }
        if !permissions.readTablet { allowInput(); return }
        setupMessage = nil
        do { try driver.start() }
        catch { setupMessage = error.localizedDescription; refresh() }
    }

    @objc func showWindow() {
        window.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
    @objc private func toggle() {
        if driver.running { startWhenAuthorized = false; setupMessage = nil; driver.stop() }
        else { start() }
        refresh()
    }
    @objc private func changeDisplay() { driver.setDisplay(displayIDs[displayPicker.indexOfSelectedItem]) }
    @objc private func changeAspect() { driver.setAspect(aspectButton.state == .on) }
    @objc private func allowAccessibility() {
        startWhenAuthorized = true
        setupMessage = "Enable W4c0m in Accessibility, then restart the app."
        Permissions.requestAccessibility()
        refresh()
    }
    @objc private func allowInput() {
        startWhenAuthorized = true
        setupMessage = "Enable W4c0m in Input Monitoring, then restart the app."
        Permissions.requestTablet()
        refresh()
    }
    @objc private func revealApp() { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
    @objc private func relaunch() {
        // Only a bundle can be relaunched through Launch Services. A plain CLI binary cannot.
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            setupMessage = "Restart this command from Terminal."
            refresh()
            return
        }
        startWhenAuthorized = false
        driver.stop()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-n", Bundle.main.bundlePath]
        do {
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw DriverError.message("Could not restart W4c0m.") }
            NSApplication.shared.terminate(nil)
        } catch { setupMessage = error.localizedDescription; refresh() }
    }
    @objc private func quit() { NSApplication.shared.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { driver.stop(); refreshTimer?.invalidate() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWindow()
        return true
    }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}
