import AppKit
import Carbon
import CoreGraphics

@main
final class KeyboardDogApp: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private static let positionKey = "PetWindowPosition"
    private static let clickThroughKey = "PetWindowClickThrough"
    private let defaults = UserDefaults.standard
    private let keyboard = KeyboardMonitor()
    private lazy var calendarReminders = CalendarReminders()
    @MainActor private lazy var calendarBadge = PetCalendarBadge(
        artworkURL: Bundle.main.url(forResource: "calendar-reminder", withExtension: "png")
    )
    private let playback: any PlaybackMonitor = {
        if #available(macOS 14.2, *) { return SystemAudioPlaybackMonitor() }
        return MusicPlaybackMonitor()
    }()
    private let arguments = ProcessInfo.processInfo.arguments
    private var petWindow: NSPanel!
    private var petView: PetView!
    private var testWindow: NSWindow?
    private var testStatus: NSTextField?
    private var testPermissionButton: NSButton?
    private var statusItem: NSStatusItem?
    private var visibilityItem: NSMenuItem!
    private var clickThroughItem: NSMenuItem!
    private var permissionItem: NSMenuItem!
    private var permissionStatus: NSMenuItem!
    private var localMonitor: Any?
    private var permissionTimer: Timer?
    private var isListening: Bool?
    private var reported: Set<String> = []

    static func main() {
        let app = NSApplication.shared
        let delegate = Self()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            try makePetWindow()
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "无法打开小狗形象"
            NSApp.activate()
            alert.runModal()
            NSApp.terminate(nil)
            return
        }

        makeStatusMenu()
        keyboard.onPress = { [weak self] keyCode, isRepeat in
            self?.animatePress(origin: "session", keyCode: keyCode, isRepeat: isRepeat)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.animatePress(origin: "local", keyCode: event.keyCode, isRepeat: event.isARepeat)
            return event
        }
        refreshPermission()
        let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.refreshPermission() }
        permissionTimer = timer
        RunLoop.main.add(timer, forMode: .common)

        petWindow.orderFrontRegardless()
        playback.onPlaybackChange = { [weak self] isPlaying in
            guard let self, self.petWindow.isVisible else { return }
            self.petView.setMusicPlaying(isPlaying)
            self.verify(isPlaying ? "audio playback active" : "audio playback stopped")
            if isPlaying, self.arguments.contains("--verify-frames") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.38) { [weak self] in
                    self?.saveVerificationFrame("audio-playback")
                }
            }
        }
        playback.start()
        calendarReminders.onUpcomingItemsChange = { [weak self] items in
            guard let self else { return }
            self.calendarBadge?.update(items: items, beside: self.petWindow)
        }
        calendarReminders.start()
        verify("application launched, pet visible: \(petWindow.isVisible), menu ready: \(statusItem?.button != nil)")
        saveVerificationFrame("idle")
        if arguments.contains("--verify-local") { checkLocalEventDelivery() }
        if arguments.contains("--request-input-monitoring") { requestInputMonitoring() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        keyboard.stop()
        playback.stop()
        calendarReminders.stop()
        petView?.stopAnimating()
        permissionTimer?.invalidate()
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if permissionItem != nil { refreshPermission() }
        calendarReminders.refresh()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if petWindow != nil { showPet() }
        return false
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if let petWindow { placePet(restoring: petWindow.frame.origin) }
    }

    func windowDidMove(_ notification: Notification) {
        guard let panel = notification.object as? NSPanel, panel === petWindow else { return }
        defaults.set(NSStringFromPoint(panel.frame.origin), forKey: Self.positionKey)
    }

    private func makePetWindow() throws {
        guard let asset = Bundle.main.url(forResource: "dog", withExtension: "png") else {
            throw CocoaError(.fileNoSuchFile)
        }

        let frame = CGRect(x: 0, y: 0, width: 288, height: 256)
        let view = try PetView(frame: frame, asset: asset)
        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentView = view
        panel.title = "pupu键盘侠"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isMovable = true
        panel.ignoresMouseEvents = defaults.bool(forKey: Self.clickThroughKey)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        petWindow = panel
        petView = view
        panel.delegate = self

        let savedPosition = defaults.string(forKey: Self.positionKey).map(NSPointFromString)
        placePet(restoring: savedPosition)
    }

    private func placePet(restoring origin: CGPoint?) {
        guard let mainScreen = NSScreen.main ?? NSScreen.screens.first else { return }
        let size = petWindow.frame.size
        var screen = mainScreen
        if let origin {
            let center = CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
            if let previousScreen = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
                screen = previousScreen
            }
        }
        let available = screen.visibleFrame
        let fallback = CGPoint(x: available.maxX - size.width - 12, y: available.minY + 10)
        let position = origin ?? fallback
        petWindow.setFrameOrigin(CGPoint(
            x: max(available.minX, min(position.x, available.maxX - size.width)),
            y: max(available.minY, min(position.y, available.maxY - size.height))
        ))
    }

    private func makeStatusMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = "PupuKeyboardDog"
        item.button?.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "pupu键盘侠")
        item.button?.toolTip = "pupu键盘侠"
        statusItem = item

        let menu = NSMenu()
        menu.autoenablesItems = false
        visibilityItem = addItem("隐藏小狗", action: #selector(toggleVisibility), to: menu)
        clickThroughItem = addItem("鼠标穿透", action: #selector(toggleClickThrough), to: menu)
        clickThroughItem.state = petWindow.ignoresMouseEvents ? .on : .off
        addItem("重置位置", action: #selector(resetPosition), to: menu)
        menu.addItem(.separator())
        permissionStatus = NSMenuItem(title: "正在检查输入监控…", action: nil, keyEquivalent: "")
        permissionStatus.isEnabled = false
        menu.addItem(permissionStatus)
        permissionItem = addItem("启用输入监控…", action: #selector(requestInputMonitoring), to: menu)
        addItem("试敲按键…", action: #selector(showTestWindow), to: menu)
        if #available(macOS 14.2, *) {
            addItem("系统音频权限…", action: #selector(openSystemAudioSettings), to: menu)
        }
        menu.addItem(.separator())
        addReminderItems(to: menu)
        menu.addItem(.separator())
        addItem("退出 pupu键盘侠", action: #selector(quit), to: menu, shortcut: "q")
        item.menu = menu
        petView.menu = menu
    }

    private func addReminderItems(to menu: NSMenu) {
        var permissionItems: [ReminderSource: NSMenuItem] = [:]
        for source in ReminderSource.allCases {
            let toggle = addItem(source.menuTitle, action: #selector(toggleReminders(_:)), to: menu)
            toggle.state = calendarReminders.isEnabled(source) ? .on : .off
            toggle.representedObject = source.rawValue
            let permission = addItem(source.permissionTitle, action: #selector(requestReminderPermissions(_:)), to: menu)
            permission.representedObject = source.rawValue
            permission.isHidden = true
            permissionItems[source] = permission
        }
        let notifications = addItem("通知权限…", action: #selector(requestReminderPermissions(_:)), to: menu)
        notifications.isHidden = true
        calendarReminders.onPermissionChange = { missing, needsNotifications in
            for (source, permission) in permissionItems {
                permission.isHidden = !missing.contains(source)
            }
            notifications.isHidden = !needsNotifications
        }
    }

    @discardableResult
    private func addItem(_ title: String, action: Selector, to menu: NSMenu, shortcut: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: shortcut)
        item.target = self
        menu.addItem(item)
        return item
    }

    @MainActor @objc private func toggleVisibility() {
        if petWindow.isVisible {
            petWindow.orderOut(nil)
            calendarBadge?.synchronize(beside: petWindow)
            petView.stopAnimating()
            visibilityItem.title = "显示小狗"
        } else {
            showPet()
        }
    }

    @MainActor private func showPet() {
        petWindow.orderFrontRegardless()
        calendarBadge?.synchronize(beside: petWindow)
        petView.setMusicPlaying(playback.isPlaying)
        visibilityItem.title = "隐藏小狗"
    }

    @objc private func toggleClickThrough() {
        petWindow.ignoresMouseEvents.toggle()
        clickThroughItem.state = petWindow.ignoresMouseEvents ? .on : .off
        defaults.set(petWindow.ignoresMouseEvents, forKey: Self.clickThroughKey)
    }

    @MainActor @objc private func resetPosition() {
        placePet(restoring: nil)
        showPet()
    }

    @objc private func requestInputMonitoring() {
        if !CGPreflightListenEventAccess() { _ = CGRequestListenEventAccess() }
        refreshPermission()
        if !keyboard.isActive,
           let settings = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ListenEvent") {
            NSWorkspace.shared.open(settings)
        }
    }

    @objc private func openSystemAudioSettings() {
        guard let settings = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ScreenCapture") else { return }
        NSWorkspace.shared.open(settings)
    }

    @objc private func toggleReminders(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, let source = ReminderSource(rawValue: name) else { return }
        let enabled = !calendarReminders.isEnabled(source)
        calendarReminders.setEnabled(enabled, for: source)
        sender.state = enabled ? .on : .off
    }

    @objc private func requestReminderPermissions(_ sender: NSMenuItem) {
        let source = (sender.representedObject as? String).flatMap(ReminderSource.init(rawValue:))
        calendarReminders.requestPermissions(for: source)
    }

    private func refreshPermission() {
        let listening = keyboard.refresh()
        guard listening != isListening else { return }
        isListening = listening
        permissionStatus.title = listening ? "输入监控已启用" : "输入监控待授权"
        permissionItem.isHidden = listening
        updateTestStatus()
        verify(listening ? "session event tap enabled" : "session event tap unavailable")
    }

    @MainActor @objc private func showTestWindow() {
        showPet()
        let window = testWindow ?? makeTestWindow()
        updateTestStatus()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func makeTestWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 358, height: 151),
            styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.title = "试敲按键"
        let content = NSView()
        window.contentView = content
        let title = NSTextField(labelWithString: "敲几下键盘，看看小狗的前爪。")
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        let detail = NSTextField(wrappingLabelWithString: "")
        detail.textColor = .secondaryLabelColor
        let button = NSButton(title: "启用输入监控…", target: self, action: #selector(requestInputMonitoring))
        let stack = NSStackView(views: [title, detail, button])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 11
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            detail.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
        window.center()
        testWindow = window
        testStatus = detail
        testPermissionButton = button
        return window
    }

    private func updateTestStatus() {
        let listening = isListening == true
        testStatus?.stringValue = listening
            ? "也可以切换到其他应用打字，小狗会跟着敲。"
            : "此窗口可以直接试敲。在其他应用里使用时，请开启输入监控。"
        testPermissionButton?.isHidden = listening
    }

    private func animatePress(origin: String, keyCode: UInt16, isRepeat: Bool) {
        guard petWindow.isVisible else { return }
        let paw = petView.press(keyCode: keyCode, isRepeat: isRepeat)
        verify("\(origin) key notification animated \(paw.rawValue) paw")
        if arguments.contains("--verify"), origin == "session",
           let frontmost = NSWorkspace.shared.frontmostApplication,
           frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            verify("another app was frontmost during system key delivery")
        }
        if arguments.contains("--verify-frames") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.092) { [weak self] in
                self?.saveVerificationFrame(paw.rawValue)
            }
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }

    /// Opt-in smoke test diagnostics never include key values, text, or timestamps.
    private func verify(_ message: String) {
        guard arguments.contains("--verify"), reported.insert(message).inserted else { return }
        FileHandle.standardOutput.write(Data((message + "\n").utf8))
    }

    private func saveVerificationFrame(_ name: String) {
        guard let option = arguments.firstIndex(of: "--verify-frames"),
              arguments.indices.contains(option + 1) else { return }
        let folder = URL(fileURLWithPath: arguments[option + 1], isDirectory: true)
        let frame = petView.bounds
        guard let bitmap = petView.bitmapImageRepForCachingDisplay(in: frame) else { return }
        petView.cacheDisplay(in: frame, to: bitmap)
        if let png = bitmap.representation(using: .png, properties: [:]) {
            try? png.write(to: folder.appendingPathComponent("\(name).png"), options: [.atomic])
        }
    }

    @MainActor private func checkLocalEventDelivery() {
        showTestWindow()
        for (index, keyCode) in [kVK_ANSI_A, kVK_ANSI_P].enumerated() {
            let delay = 0.45 + Double(index) * 0.64
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let window = self?.testWindow,
                      let event = NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil,
                        characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(keyCode)
                      ) else { return }
                NSApp.postEvent(event, atStart: false)
            }
        }
    }
}
