// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let driver: TabletDriver
    private var window: NSWindow!
    private var statusItem: NSStatusItem!
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private let sampleLabel = NSTextField(labelWithString: "")
    private let accessLabel = NSTextField(labelWithString: "")
    private let toggleButton = NSButton(title: "Démarrer", target: nil, action: nil)
    private let displayPicker = NSPopUpButton(frame: .zero, pullsDown: false)
    private let aspectButton = NSButton(checkboxWithTitle: "Conserver les proportions (zone active centrée)", target: nil, action: nil)
    private var refreshTimer: Timer?
    private var displayIDs: [CGDirectDisplayID?] = []
    private var lastPermissions: Permissions?
    private var setupMessage: String?
    private var startWhenAuthorized = false

    init(driver: TabletDriver) { self.driver = driver }

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        buildWindow()
        driver.onStatus = { [weak self] in self?.refresh() }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.refresh() }
        showWindow()
        log("Application : \(Bundle.main.bundlePath)")
        // Starting explicitly guides the user through missing permissions; polling never prompts.
        if Permissions.current.ready { start() }
        refresh()
    }

    private func buildMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Afficher W4c0m", action: #selector(showWindow), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Démarrer / mettre en pause", action: #selector(toggle), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quitter W4c0m", action: #selector(quit), keyEquivalent: "q").target = self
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
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 540),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "W4c0m — Intuos CTH-680"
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
        let title = NSTextField(labelWithString: "Wacom Intuos CTH-680")
        title.font = .systemFont(ofSize: 21, weight: .semibold)
        stack.addArrangedSubview(title)
        stack.addArrangedSubview(NSTextField(labelWithString: "CTH-680 USB · position absolue"))
        statusLabel.font = .systemFont(ofSize: 13, weight: .medium)
        statusLabel.preferredMaxLayoutWidth = 530
        stack.addArrangedSubview(statusLabel)
        sampleLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        stack.addArrangedSubview(sampleLabel)
        stack.addArrangedSubview(NSTextField(labelWithString: "Pointe : clic gauche · bouton 1 : droit · bouton 2 : milieu"))

        let displayRow = NSStackView()
        displayRow.spacing = 10
        displayRow.addArrangedSubview(NSTextField(labelWithString: "Écran :"))
        displayPicker.target = self; displayPicker.action = #selector(changeDisplay)
        displayRow.addArrangedSubview(displayPicker)
        stack.addArrangedSubview(displayRow)
        populateDisplays()
        aspectButton.state = driver.engine.mapping.preserveAspect ? .on : .off
        aspectButton.target = self; aspectButton.action = #selector(changeAspect)
        stack.addArrangedSubview(aspectButton)

        accessLabel.font = .systemFont(ofSize: 12)
        stack.addArrangedSubview(accessLabel)
        let permissionRow = NSStackView()
        permissionRow.spacing = 8
        permissionRow.addArrangedSubview(NSButton(title: "Autoriser l’accessibilité…", target: self, action: #selector(allowAccessibility)))
        permissionRow.addArrangedSubview(NSButton(title: "Autoriser la lecture…", target: self, action: #selector(allowInput)))
        permissionRow.addArrangedSubview(NSButton(title: "Afficher l’app", target: self, action: #selector(revealApp)))
        stack.addArrangedSubview(permissionRow)
        let actionRow = NSStackView()
        actionRow.spacing = 12
        toggleButton.target = self; toggleButton.action = #selector(toggle)
        toggleButton.bezelStyle = .rounded
        actionRow.addArrangedSubview(toggleButton)
        actionRow.addArrangedSubview(NSButton(title: "Relancer", target: self, action: #selector(relaunch)))
        actionRow.addArrangedSubview(NSButton(title: "Quitter", target: self, action: #selector(quit)))
        stack.addArrangedSubview(actionRow)
        let note = NSTextField(wrappingLabelWithString: "Active W4c0m dans les deux réglages. Si les interrupteurs sont déjà activés mais que l’accès reste refusé, retire l’ancienne entrée avec −, puis ajoute cette application avec +. Le bouton « Afficher l’app » la sélectionne dans le Finder. Termine par « Relancer ».")
        note.font = .systemFont(ofSize: 11)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = 530
        stack.addArrangedSubview(note)
    }

    private func populateDisplays() {
        let displays = DisplayInfo.all()
        let ids: [CGDirectDisplayID?] = [nil] + displays.map { Optional($0.id) }
        guard ids != displayIDs else { return }
        let oldIndex = displayPicker.indexOfSelectedItem
        let selected = displayIDs.indices.contains(oldIndex) ? displayIDs[oldIndex] : nil
        displayIDs = ids
        displayPicker.removeAllItems()
        displayPicker.addItem(withTitle: "Écran principal (automatique)")
        for display in displays {
            displayPicker.addItem(withTitle: "\(display.name) — \(Int(display.bounds.width)) × \(Int(display.bounds.height))")
        }
        displayPicker.selectItem(at: displayIDs.firstIndex(of: selected) ?? 0)
    }

    private func refresh() {
        guard window != nil else { return }
        let permissions = Permissions.current
        if permissions != lastPermissions {
            log("Autorisations : \(permissions.diagnostic)")
            lastPermissions = permissions
        }
        if startWhenAuthorized && permissions.ready && !driver.running {
            startWhenAuthorized = false
            start()
            return
        }
        if driver.running { statusLabel.stringValue = driver.status }
        else if let setupMessage { statusLabel.stringValue = setupMessage }
        else if !permissions.ready { statusLabel.stringValue = "Autorise W4c0m pour activer le stylet." }
        else { statusLabel.stringValue = driver.status }
        toggleButton.title = driver.running ? "Mettre en pause" : permissions.ready ? "Démarrer" : "Configurer les accès…"
        statusItem.button?.title = driver.running && driver.connected ? "W4c0m ●" : "W4c0m"
        let accessibility = permissions.postEvents ? "OK" : permissions.accessibility ? "relance nécessaire" : "à autoriser"
        accessLabel.stringValue = "Accessibilité : \(accessibility) · Surveillance de l’entrée : \(permissions.readTablet ? "OK" : "à autoriser")"
        if let report = driver.lastReport {
            sampleLabel.stringValue = "x \(report.x)   y \(report.y)   pression \(report.pressure)   · \(driver.penReportCount) paquets"
        } else { sampleLabel.stringValue = "En attente des données du stylet…" }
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
        setupMessage = "Dans Accessibilité, active W4c0m. Si l’entrée est déjà activée, ajoute à nouveau cette application, puis clique sur « Relancer »."
        Permissions.requestAccessibility()
        refresh()
    }
    @objc private func allowInput() {
        startWhenAuthorized = true
        setupMessage = "Dans Surveillance de l’entrée, active W4c0m, puis clique sur « Relancer » si macOS le demande."
        Permissions.requestTablet()
        refresh()
    }
    @objc private func revealApp() { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
    @objc private func relaunch() {
        // Only a bundle can be relaunched through Launch Services. A plain CLI binary cannot.
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            setupMessage = "Quitte cette version en ligne de commande et relance-la depuis le Terminal."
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
            guard process.terminationStatus == 0 else { throw DriverError.message("Impossible de relancer W4c0m.") }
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
