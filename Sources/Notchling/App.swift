import AppKit
import Carbon.HIToolbox
import SwiftUI

@main
enum NotchlingMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

/// Borderless, non-activating panel that sits over the notch.
final class NotchPanel: NSPanel {
    init(rect: NSRect) {
        super.init(contentRect: rect,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class ClickThroughHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var panel: NotchPanel!
    private var model: NotchModel!
    private var statusItem: NSStatusItem!
    private var screen: NSScreen!
    private var timers: [Timer] = []

    private let windowSize = CGSize(width: 860, height: 400)
    private var dragBaseline = 0
    private let dragPasteboard = NSPasteboard(name: .drag)

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if let dir = ProcessInfo.processInfo.environment["NOTCHLING_SNAPSHOT"] { Snapshots.run(into: dir); return }
        #endif
        model = NotchModel()
        panel = NotchPanel(rect: NSRect(origin: .zero, size: windowSize))
        let host = ClickThroughHostingView(rootView: NotchRootView(model: model))
        host.sizingOptions = []
        panel.contentView = host

        model.requestKey = { [weak self] in
            guard let self else { return }
            NSApp.activate()
            self.panel.makeKeyAndOrderFront(nil)
        }
        model.resignKey = {
            if NSApp.isActive { NSApp.deactivate() }
        }

        layoutPanel()
        panel.orderFrontRegardless()
        setupStatusItem()

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.layoutPanel() }
        }

        let tracker = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.trackMouse() }
        }
        let second = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.tickSecond() }
        }
        let slow = Timer(timeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.tickSlow() }
        }
        for t in [tracker, second, slow] { RunLoop.main.add(t, forMode: .common) }
        timers = [tracker, second, slow]

        // Esc closes the notch.
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, e.keyCode == UInt16(kVK_Escape), self.model.isOpen else { return e }
            self.model.close()
            return nil
        }
        HotKey.register(id: 1, keyCode: kVK_Space) { [weak self] in self?.model.toggleClaude() }
        HotKey.register(id: 2, keyCode: kVK_ANSI_N) { [weak self] in
            guard let m = self?.model else { return }
            if m.isOpen { m.close() } else { m.pinned = true; m.open() }
        }
        HotKey.register(id: 3, keyCode: kVK_ANSI_P) { [weak self] in self?.model.music.playPause() }
        HotKey.register(id: 4, keyCode: kVK_ANSI_K) { [weak self] in self?.model.toggleToolbox() }
        HotKey.register(id: 5, keyCode: kVK_ANSI_T) { [weak self] in self?.model.toolbox.grabText() }
    }

    private func layoutPanel() {
        let s = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main ?? NSScreen.screens[0]
        screen = s
        let f = s.frame
        if s.safeAreaInsets.top > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            model.notchSize = CGSize(width: f.width - l.width - r.width, height: s.safeAreaInsets.top)
            model.hasNotch = true
        } else {
            model.hasNotch = false
            // No physical notch: draw a virtual one over the menu bar.
            model.notchSize = CGSize(width: 180, height: max(NSStatusBar.system.thickness, 24))
        }
        panel.setFrame(NSRect(x: f.midX - windowSize.width / 2, y: f.maxY - windowSize.height,
                              width: windowSize.width, height: windowSize.height), display: true)
    }

    private func hitRect() -> NSRect {
        let size = model.currentSize
        let f = screen.frame
        let pad: CGFloat = model.isOpen ? 6 : 2
        return NSRect(x: f.midX - size.width / 2 - pad, y: f.maxY - size.height - pad,
                      width: size.width + 2 * pad, height: size.height + pad)
    }

    private func trackMouse() {
        let inside = hitRect().contains(NSEvent.mouseLocation)
        if panel.ignoresMouseEvents == inside { panel.ignoresMouseEvents = !inside }
        let pressed = NSEvent.pressedMouseButtons & 1 != 0
        let dragCount = dragPasteboard.changeCount
        if !pressed { dragBaseline = dragCount }
        if inside && pressed && dragCount != dragBaseline { model.fileDragHover() }
        model.mouse(inside: inside)
        model.updateLyricLine()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Notchling")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(withTitle: tr("Open Notchling  (⌃⌥N)", "Notchling megnyitása  (⌃⌥N)"), action: #selector(openPinned), keyEquivalent: "").target = self
        menu.addItem(withTitle: tr("Claude chat  (⌃⌥Space)", "Claude chat  (⌃⌥Space)"), action: #selector(openClaude), keyEquivalent: "").target = self
        menu.addItem(withTitle: tr("Ask about my screen", "Kérdezz a képernyőmről"), action: #selector(askScreen), keyEquivalent: "").target = self
        menu.addItem(withTitle: tr("Tools  (⌃⌥K)", "Eszköztár  (⌃⌥K)"), action: #selector(openToolbox), keyEquivalent: "").target = self
        menu.addItem(withTitle: tr("Grab text from screen  (⌃⌥T)", "Szöveg kimásolása a képernyőről  (⌃⌥T)"), action: #selector(grabText), keyEquivalent: "").target = self
        menu.addItem(withTitle: tr("Shelf", "Polc"), action: #selector(openShelf), keyEquivalent: "").target = self
        menu.addItem(withTitle: tr("Today", "Ma"), action: #selector(openTools), keyEquivalent: "").target = self
        menu.addItem(withTitle: tr("Settings…", "Beállítások…"), action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: tr("Quit", "Kilépés"), action: #selector(quit), keyEquivalent: "q").target = self
    }

    @objc private func askScreen() { model.askAboutScreen(); model.open() }
    @objc private func openToolbox() { model.toggleToolbox() }
    @objc private func grabText() { model.toolbox.grabText() }
    @objc private func openSettings() { model.pinned = true; model.tab = .settings; model.open() }
    @objc private func openPinned() { model.pinned = true; model.open() }
    @objc private func openClaude() { model.toggleClaude() }
    @objc private func openShelf() { model.pinned = true; model.tab = .shelf; model.open() }
    @objc private func openTools() { model.pinned = true; model.tab = .tools; model.open() }
    @objc private func quit() { NSApp.terminate(nil) }
}

/// Global hotkeys with ⌃⌥ (Carbon, no Accessibility permission needed).
enum HotKey {
    nonisolated(unsafe) private static var actions: [UInt32: @MainActor () -> Void] = [:]
    nonisolated(unsafe) private static var refs: [EventHotKeyRef?] = []
    nonisolated(unsafe) private static var installed = false

    @MainActor static func register(id: UInt32, keyCode: Int, _ handler: @escaping @MainActor () -> Void) {
        actions[id] = handler
        if !installed {
            installed = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var hk = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
                let id = hk.id
                DispatchQueue.main.async { MainActor.assumeIsolated { HotKey.actions[id]?() } }
                return noErr
            }, 1, &spec, nil, nil)
        }
        var ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(keyCode), UInt32(controlKey | optionKey),
                            EventHotKeyID(signature: OSType(0x4E544C47), id: id), GetApplicationEventTarget(), 0, &ref)
        refs.append(ref)
    }
}
