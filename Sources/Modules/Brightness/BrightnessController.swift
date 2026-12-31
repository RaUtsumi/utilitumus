import AppKit
import Combine

private final class ShadePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        hasShadow = false
        backgroundColor = .black
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        canHide = false
        animationBehavior = .none
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }
}

@MainActor final class BrightnessController: NSObject, BrightnessModel {
    @Published private(set) var state = BrightnessState()
    @Published private(set) var actionError: String?
    private var panels: [String: ShadePanel] = [:]
    private var frames: [String: NSRect] = [:]
    private var running = false
    private var retry: Task<Void, Never>?
    private let pauseKey = "Brightness.Paused"
    private let levelKey = "Brightness.Level."

    func start() {
        guard !running else { return }
        running = true
        NotificationCenter.default.addObserver(self, selector: #selector(changed),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.screensDidWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(changed), name: name, object: nil)
        }
        refresh()
    }

    func stop() {
        running = false
        retry?.cancel()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        panels.values.forEach { $0.orderOut(nil) }
        panels.removeAll()
        frames.removeAll()
    }

    // macOS может завершить перестановку окон уже после уведомления о смене Space.
    @objc private func changed(_ notification: Notification) {
        refresh()
        retry?.cancel()
        retry = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            self?.refresh()
        }
    }

    private func refresh() {
        guard running else { return }
        frames.removeAll()
        var next = BrightnessState(paused: Kit.defaults.bool(forKey: pauseKey))
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { continue }
            let display = number.uint32Value
            var id = String(display)
            if let uuid = CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue() {
                id = CFUUIDCreateString(nil, uuid) as String
            }
            if frames[id] != nil { id += "-\(display)" }
            frames[id] = screen.frame
            let level = Kit.defaults.integer(forKey: levelKey + id)
            next.displays.append(.init(id: id, name: screen.localizedName, builtin: CGDisplayIsBuiltin(display) != 0,
                                       level: BrightnessState.range.contains(level) ? level : 100))
        }
        if next != state { state = next }
        render()
    }

    func send(_ action: BrightnessAction) {
        var next = state
        guard running, next.apply(action) else {
            actionError = "Экран недоступен или уровень вне диапазона"
            return
        }
        actionError = nil
        for display in next.displays where !state.displays.contains(display) {
            Kit.defaults.set(display.level, forKey: levelKey + display.id)
        }
        if next.paused != state.paused { Kit.defaults.set(next.paused, forKey: pauseKey) }
        state = next
        render()
    }

    private func render() {
        let active = state.displays.filter { !state.paused && $0.level < 100 }
        for key in Array(panels.keys) where !active.contains(where: { $0.id == key }) {
            panels.removeValue(forKey: key)?.orderOut(nil)
        }
        for item in active {
            guard let frame = frames[item.id] else { continue }
            let panel = panels[item.id] ?? ShadePanel(frame: frame)
            panels[item.id] = panel
            if panel.frame != frame { panel.setFrame(frame, display: true) }
            panel.alphaValue = CGFloat(100 - item.level) / 100
            panel.orderFrontRegardless()
        }
    }
}
