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
    private var displayIDs: [String: CGDirectDisplayID] = [:]
    private var gamma: [String: BrightnessGamma] = [:]
    private let useGamma: Bool
    private var running = false
    private var retry: Task<Void, Never>?
    private let pauseKey = "Brightness.Paused"
    private let levelKey = "Brightness.Level."

    private let syncKey = "Brightness.FollowMac"
    private let offsetKey = "Brightness.Offset."
    private let mac: MacBrightness
    private var offsets: [String: Int] = [:]
    private var builtinID: CGDirectDisplayID?
    private var monitor: Timer?
    private var unsubscribe: (() -> Void)?

    init(useGamma: Bool = true, mac: MacBrightness = .system) {
        self.mac = mac
        self.useGamma = useGamma
        super.init()
    }

    func start() {
        guard !running else { return }
        running = true
        NotificationCenter.default.addObserver(self, selector: #selector(systemChanged),
            name: MacBrightnessEvents.changed, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(terminating),
            name: NSApplication.willTerminateNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(changed),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.screensDidWakeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(changed), name: name, object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(sleeping),
            name: NSWorkspace.screensDidSleepNotification, object: nil)
        refresh()
    }

    @objc private func systemChanged(_ notification: Notification) {
        if monitor != nil { readSystemLevel() }
    }

    @objc private func sleeping(_ notification: Notification) {
        retry?.cancel()
        stopMonitoring()
    }

    private func stopMonitoring() {
        unsubscribe?()
        unsubscribe = nil
        monitor?.invalidate()
        monitor = nil
    }

    @objc private func terminating(_ notification: Notification) { stop() }

    func stop() {
        running = false
        stopMonitoring()
        builtinID = nil
        retry?.cancel()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        panels.values.forEach { $0.orderOut(nil) }
        panels.removeAll()
        gamma.values.forEach { $0.restore() }
        gamma.removeAll()
        displayIDs.removeAll()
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
        displayIDs.removeAll()
        var next = BrightnessState(paused: Kit.defaults.bool(forKey: pauseKey))
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { continue }
            let display = number.uint32Value
            var id = String(display)
            if let uuid = CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue() {
                id = CFUUIDCreateString(nil, uuid) as String
            }
            if frames[id] != nil { id += "-\(display)" }
            displayIDs[id] = display
            frames[id] = screen.frame
            let level = Kit.defaults.integer(forKey: levelKey + id)
            next.displays.append(.init(id: id, name: screen.localizedName, builtin: CGDisplayIsBuiltin(display) != 0,
                                       level: BrightnessState.range.contains(level) ? level : 100))
        }
        let builtin = next.displays.first(where: { $0.builtin })
        builtinID = builtin.flatMap { displayIDs[$0.id] }
        let saved = Kit.defaults.object(forKey: syncKey) as? Bool
        #if KIT_TEST_DEFAULTS
        let enabled = saved ?? false
        #else
        let enabled = saved ?? (builtinID != nil)
        #endif
        next.syncEnabled = enabled
        if enabled {
            offsets.removeAll()
            for item in next.displays where !item.builtin {
                let key = offsetKey + item.id
                if let offset = Kit.defaults.object(forKey: key) as? Int, (-100...100).contains(offset) {
                    offsets[item.id] = offset
                } else if let builtin {
                    saveOffset(item.level - builtin.level, id: item.id)
                }
            }
            if let id = builtinID, let level = mac.read(id) {
                next.follow(level, offsets: offsets)
            } else if state.followingMac {
                // При закрытии крышки внешний экран остаётся на последнем уровне.
                for display in state.displays where !display.builtin {
                    Kit.defaults.set(display.level, forKey: levelKey + display.id)
                    if let i = next.displays.firstIndex(where: { $0.id == display.id }) {
                        next.displays[i].level = display.level
                    }
                }
            }
        }
        if next != state { state = next }
        stopMonitoring()
        if enabled, let id = builtinID {
            unsubscribe = MacBrightnessEvents.observe(id)
            // macOS может объединять уведомления при удержании клавиши.
            let timer = Timer(timeInterval: unsubscribe == nil ? 0.2 : 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.readSystemLevel() }
            }
            timer.tolerance = 0.04
            RunLoop.main.add(timer, forMode: .common)
            monitor = timer
        }
        render()
    }

    private func saveOffset(_ offset: Int, id: String) {
        offsets[id] = offset
        Kit.defaults.set(offset, forKey: offsetKey + id)
    }

    // Изменения от macOS никогда не записываются обратно в подсветку.
    func readSystemLevel() {
        guard running, state.syncEnabled == true, let id = builtinID,
              let level = mac.read(id), level != state.systemLevel else { return }
        var next = state
        next.follow(level, offsets: offsets)
        state = next
        render()
    }

    func send(_ action: BrightnessAction) {
        guard running else { return }
        actionError = nil
        if case .sync(let enabled) = action {
            if !enabled && state.followingMac {
                for display in state.displays {
                    Kit.defaults.set(display.builtin ? 100 : display.level, forKey: levelKey + display.id)
                }
            }
            Kit.defaults.set(enabled, forKey: syncKey)
            refresh()
            return
        }
        readSystemLevel()
        var next = state
        guard next.apply(action) else {
            actionError = "Экран недоступен или уровень вне диапазона"
            return
        }
        if state.followingMac, let id = builtinID, let level = state.systemLevel {
            let target = next.displays.first(where: { $0.builtin })?.level ?? level
            if target != level && !mac.write(id, target) {
                actionError = "macOS не удалось изменить яркость встроенного экрана"
                return
            }
            if case let .set(key, requested) = action {
                for display in next.displays where !display.builtin && (key == "all" || display.id == key) {
                    saveOffset(key == "all" ? 0 : requested - level, id: display.id)
                }
            }
            next.follow(target, offsets: offsets)
        } else {
            for display in next.displays where !state.displays.contains(display) {
                Kit.defaults.set(display.level, forKey: levelKey + display.id)
            }
            if let builtin = next.displays.first(where: { $0.builtin }), next.displays != state.displays {
                for display in next.displays where !display.builtin {
                    saveOffset(display.level - builtin.level, id: display.id)
                }
            }
        }
        if next.paused != state.paused { Kit.defaults.set(next.paused, forKey: pauseKey) }
        state = next
        render()
    }

    private func render() {
        // Встроенный дисплей уже изменил аппаратную яркость. Не затемняем его повторно.
        let dimmed = state.displays.filter {
            !state.paused && $0.level < 100 && !($0.builtin && state.followingMac)
        }
        for key in Array(gamma.keys) where !dimmed.contains(where: { $0.id == key }) || gamma[key]?.display != displayIDs[key] {
            gamma.removeValue(forKey: key)?.restore()
        }
        let active = dimmed.filter { item in
            guard useGamma, let display = displayIDs[item.id] else { return true }
            return !gamma[item.id, default: BrightnessGamma(display: display)].set(item.level)
        }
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
