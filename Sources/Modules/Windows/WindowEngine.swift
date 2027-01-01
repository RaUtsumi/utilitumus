import AppKit
import ApplicationServices

private struct ManagedWindow {
    let element: AXUIElement
    let pid: pid_t
    let rect: CGRect

    static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success else { return nil }
        return result
    }

    static func child(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let result = value(element, attribute), CFGetTypeID(result) == AXUIElementGetTypeID() else { return nil }
        return (result as! AXUIElement)
    }

    static func frame(_ element: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero, size = CGSize.zero
        guard let p = value(element, kAXPositionAttribute), let s = value(element, kAXSizeAttribute),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID(),
              AXValueGetValue(p as! AXValue, .cgPoint, &origin), AXValueGetValue(s as! AXValue, .cgSize, &size),
              size.width > 0, size.height > 0 else { return nil }
        return CGRect(origin: origin, size: size)
    }

    init?(_ element: AXUIElement, ignored: [String]) {
        var pid: pid_t = 0
        AXUIElementSetMessagingTimeout(element, 0.12)
        guard AXUIElementGetPid(element, &pid) == .success,
              let app = NSRunningApplication(processIdentifier: pid), !app.isHidden,
              !ignored.contains(app.bundleIdentifier ?? ""),
              Self.value(element, kAXSubroleAttribute) as? String == kAXStandardWindowSubrole,
              Self.value(element, kAXMinimizedAttribute) as? Bool != true,
              Self.value(element, "AXFullScreen") as? Bool != true,
              let rect = Self.frame(element) else { return nil }
        self.element = element
        self.pid = pid
        self.rect = rect
    }

    func apply(_ frame: CGRect, verify: Bool = true) -> Bool {
        var pos = frame.origin, size = frame.size
        guard let p = AXValueCreate(.cgPoint, &pos), let s = AXValueCreate(.cgSize, &size) else { return false }
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, s)
        AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, p)
        // При переходе на больший экран исходный монитор мог ограничить размер.
        AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, s)
        let positioned = AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, p)
        return verify ? WindowLayout.matches(Self.frame(element), frame) : positioned == .success
    }
}

@MainActor
final class WindowEngine {
    var report: ((String?) -> Void)?
    private var settings = WindowsSettings()
    private var enabled = false
    private var appObserver: NSObjectProtocol?
    private var lastApp: NSRunningApplication?
    private var mouse: Any?
    private var panel: NSPanel?
    private var press = WindowPress<ManagedWindow>()
    private var zoom = WindowZoomHistory<AXUIElement> { CFEqual($0, $1) }
    private var moved = false
    private var bottomOrigin: String?
    var appChanged: (() -> Void)?
    private var pending: CGRect?
    private var history: [ManagedWindow] = []
    private var sidebar: ManagedWindow?
    private var animation: Task<Void, Never>?
    var pin: ((String, Bool) -> Void)?
    private var previous: (window: AXUIElement, id: String, rect: CGRect, cycle: Int)?
    private var top: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }
    private var visible: [CGRect] { NSScreen.screens.map { WindowLayout.flip($0.visibleFrame, top: top) } }
    private var screens: [CGRect] { visible.map(usable) }

    private func workspace(_ area: CGRect) -> CGRect {
        WindowLayout.reserveStrip(in: area, settings: settings)
    }

    private func usable(_ screen: CGRect) -> CGRect {
        let area = workspace(screen)
        guard let sidebar, area.intersects(sidebar.rect) else { return area }
        return WindowLayout.sidebar(in: area, settings: settings).remaining
    }

    func refreshSidebar() {
        sidebar = nil
        guard enabled, settings.todoPaused != true, let id = settings.todoApp, !settings.ignored.contains(id),
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else { return }
        let ax = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(ax, 0.12)
        guard let element = ManagedWindow.child(ax, kAXMainWindowAttribute),
              let window = ManagedWindow(element, ignored: settings.ignored), !visible.isEmpty else { return }
        let screen = visible[WindowLayout.screen(window.rect, in: visible)]
        let frame = WindowLayout.sidebar(in: workspace(screen), settings: settings).panel
        if window.rect != frame { put(window, frame, animated: false) }
        sidebar = ManagedWindow(element, ignored: settings.ignored)
    }
    private var cursor: CGPoint {
        let point = NSEvent.mouseLocation
        return CGPoint(x: point.x, y: top - point.y)
    }

    func trackApps() {
        updateApp()
        appObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                                      object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateApp() }
        }
    }

    private func updateApp() {
        appChanged?()
        if enabled && settings.todoApp != nil { refreshSidebar() }
        guard let app = NSWorkspace.shared.frontmostApplication, app.activationPolicy == .regular,
              app.bundleIdentifier != Kit.hubBundleID, app.processIdentifier != getpid() else { return }
        lastApp = app
    }

    func configure(_ settings: WindowsSettings, enabled: Bool) {
        let changed = self.settings.todoApp != settings.todoApp || settings.todoPaused == true
        if changed, self.enabled, let sidebar, let i = history.firstIndex(where: { CFEqual($0.element, sidebar.element) }) {
            _ = sidebar.apply(history.remove(at: i).rect)
        }
        self.settings = settings
        self.enabled = enabled
        refreshSidebar()
        cancelDrag()
        if let mouse { NSEvent.removeMonitor(mouse); self.mouse = nil }
        if enabled && (settings.snap || settings.doubleClickTitle == true) {
            mouse = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
                MainActor.assumeIsolated { self?.handle(event) }
            }
        }
    }

    func stop() {
        animation?.cancel(); animation = nil
        configure(settings, enabled: false)
        if let appObserver { NSWorkspace.shared.notificationCenter.removeObserver(appObserver); self.appObserver = nil }
        history.removeAll()
        zoom.removeAll()
        previous = nil
        lastApp = nil
    }

    private func underPointer(titleOnly: Bool = false) -> ManagedWindow? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.12)
        let point = cursor
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &element) == .success, let element,
              let window = ManagedWindow.child(element, kAXWindowAttribute) ?? (ManagedWindow.value(element, kAXRoleAttribute) as? String == kAXWindowRole ? element : nil)
        else { return nil }
        guard let managed = ManagedWindow(window, ignored: settings.ignored) else { return nil }
        if titleOnly {
            let title = ManagedWindow.child(window, kAXTitleUIElementAttribute)
            guard WindowLayout.isTitle(point, in: managed.rect, isWindowBackground: CFEqual(window, element),
                                       isTitleElement: title.map { CFEqual(element, $0) } ?? false) else { return nil }
        }
        return managed
    }

    private func toggleMaximize(_ window: ManagedWindow) {
        let displays = visible
        guard enabled, settings.doubleClickTitle == true, !displays.isEmpty,
              let current = ManagedWindow(window.element, ignored: settings.ignored), current.rect == window.rect else { return }
        let area = usable(displays[WindowLayout.screen(window.rect, in: displays)])
        guard let full = WindowLayout.target("full", rect: window.rect, screen: area, settings: settings) else { return }
        previous = nil
        if let target = zoom.target(for: window.element, current: window.rect, full: full) {
            put(current, target, titleZoom: true)
        }
    }

    private func current(_ shortcut: Bool) -> ManagedWindow? {
        if shortcut && settings.pointer { return underPointer() }
        let app = shortcut ? NSWorkspace.shared.frontmostApplication : lastApp
        guard let app, !app.isTerminated else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.12)
        guard let window = ManagedWindow.child(element, kAXFocusedWindowAttribute) ?? ManagedWindow.child(element, kAXMainWindowAttribute) else { return nil }
        return ManagedWindow(window, ignored: settings.ignored)
    }

    private func put(_ window: ManagedWindow, _ rect: CGRect, remember: Bool = true, animated: Bool = true,
                     titleZoom: Bool = false) {
        if !titleZoom { zoom.forget(window.element) }
        if animated {
            animation?.cancel()
            animation = nil
        }
        if settings.animate && animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            animation = Task { @MainActor [weak self] in
                for index in 1...9 {
                    guard !Task.isCancelled, self?.enabled == true else { return }
                    let frame = WindowLayout.interpolate(from: window.rect, to: rect, progress: CGFloat(index) / 9)
                    guard window.apply(frame, verify: index == 9) else { self?.report?("Не удалось применить размер или положение окна"); return }
                    try? await Task.sleep(nanoseconds: 15_000_000)
                }
            }
        } else if !window.apply(rect) { report?("Не удалось применить размер или положение окна"); return }
        if remember && !history.contains(where: { CFEqual($0.element, window.element) }) {
            history.append(window)
            if history.count > 256 { history.removeFirst() }
        }
        if animated && settings.follow { CGWarpMouseCursorPosition(CGPoint(x: rect.midX, y: rect.midY)) }
    }

    func execute(_ id: String, shortcut: Bool) {
        guard enabled else { return }
        report?(nil)
        let displays = visible
        let areas = displays.map(usable)
        guard !areas.isEmpty else { return }
        if id == "undoAll" {
            let saved = history.filter { item in
                guard let sidebar else { return true }
                return !CFEqual(item.element, sidebar.element)
            }
            history.removeAll { item in
                guard let sidebar else { return true }
                return !CFEqual(item.element, sidebar.element)
            }
            restore(saved)
            return
        }
        guard let window = current(shortcut) else { report?("Нет доступного окна для этой команды"); return }
        if id == "todoLeft" || id == "todoRight" {
            if let app = NSRunningApplication(processIdentifier: window.pid)?.bundleIdentifier { pin?(app, id == "todoRight") }
            return
        }
        let groupCommands = ["tile", "rows", "columns", "tileApp", "cascade", "cascadeApp", "stack", "cycle", "back"]
        if let sidebar, CFEqual(sidebar.element, window.element), !groupCommands.contains(id) {
            report?("Чтобы переместить это окно, отключи боковую панель в настройках")
            return
        }
        let index = WindowLayout.screen(window.rect, in: displays)
        let area = areas[index]
        if id == "restore" {
            guard let i = history.firstIndex(where: { CFEqual($0.element, window.element) }) else { report?("Нет прежнего размера"); return }
            restore([history.remove(at: i)])
            previous = nil
            return
        }
        if id == "next" || id == "previous" || id.hasPrefix("display") {
            let destination = id.hasPrefix("display") ? (Int(id.dropFirst(7)) ?? 0) - 1 :
                WindowLayout.neighbor(of: index, in: displays, forward: id == "next", wrap: true)
            guard let destination, areas.indices.contains(destination), index != destination else {
                report?("Другой монитор недоступен")
                return
            }
            previous = nil
            put(window, WindowLayout.monitorTransfer(id, rect: window.rect, from: area, to: areas[destination], settings: settings))
            return
        }
        if groupCommands.contains(id) {
            arrange(id, window: window, display: displays[index], area: area)
            return
        }
        var cycle = 0, destination = index
        let repeated = previous.map { $0.id == id && CFEqual($0.window, window.element) && $0.rect == window.rect } ?? false
        let onHalf = (id == "left" || id == "right") && settings.repetition == .adjacentOrSizes &&
            WindowLayout.half(window.rect, in: area, settings: settings) == id
        if repeated || onHalf {
            (destination, cycle) = WindowLayout.repeatTarget(id, mode: settings.repetition, index: index,
                                                             screens: displays, cycle: repeated ? (previous?.cycle ?? 0) : 0)
        }
        let source = destination == index ? window.rect :
            WindowLayout.transfer(window.rect, from: area, to: areas[destination], preserveSize: true)
        let crossed = destination != index && (area.maxX <= areas[destination].minX || areas[destination].maxX <= area.minX)
        let placed = crossed ? WindowLayout.arrival(id) : id
        guard let rect = WindowLayout.target(placed, rect: source, screen: areas[destination], settings: settings, cycle: cycle) else { return }
        put(window, rect)
        previous = (window.element, placed, rect, cycle)
    }

    private func restore(_ saved: [ManagedWindow]) {
        guard enabled, let item = saved.first, let screen = screens.first else { return }
        if let current = ManagedWindow(item.element, ignored: settings.ignored) {
            let rect = screens.contains { $0.intersects(item.rect) } ? item.rect : WindowLayout.fit(item.rect, in: screen)
            put(current, rect, remember: false, animated: false)
        }
        if saved.count > 1 { DispatchQueue.main.async { [weak self] in self?.restore(Array(saved.dropFirst())) } }
    }

    /// Берём только окна текущего рабочего стола и экрана. Список Core Graphics задаёт порядок спереди назад.
    private func arrange(_ id: String, window: ManagedWindow, display: CGRect, area: CGRect) {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return }
        var frames: [(pid_t, CGRect)] = []
        for info in list {
            guard info[kCGWindowLayer as String] as? Int == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, !id.hasSuffix("App") || pid == window.pid,
                  let dictionary = info[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: dictionary as CFDictionary),
                  WindowLayout.groupIncludes(frame, display: display) else { continue }
            frames.append((pid, frame))
        }
        var cache: [pid_t: [ManagedWindow]] = [:]
        var windows: [ManagedWindow] = []
        for (pid, frame) in frames {
            if cache[pid] == nil {
                let app = AXUIElementCreateApplication(pid)
                AXUIElementSetMessagingTimeout(app, 0.12)
                let elements = ManagedWindow.value(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
                cache[pid] = elements.compactMap { ManagedWindow($0, ignored: settings.ignored) }
            }
            if let index = cache[pid]?.firstIndex(where: { $0.rect.integral == frame.integral }),
               let match = cache[pid]?.remove(at: index) {
                if let sidebar, CFEqual(sidebar.element, match.element) { continue }
                windows.append(match)
            }
        }
        if id == "cycle" || id == "back" {
            let others = windows.filter { $0.rect == window.rect && !CFEqual($0.element, window.element) }
            if let next = id == "cycle" ? others.last : others.first {
                NSRunningApplication(processIdentifier: next.pid)?.activate(options: [])
                AXUIElementPerformAction(next.element, kAXRaiseAction as CFString)
            }
            return
        }
        for (index, item) in windows.enumerated() {
            let rect = WindowLayout.group(id, index: windows.count - 1 - index, count: windows.count, screen: area, settings: settings)
            put(item, rect, animated: false)
        }
    }

    private func cancelDrag() {
        press = WindowPress()
        moved = false
        bottomOrigin = nil
        pending = nil
        panel?.orderOut(nil)
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            cancelDrag()
            if settings.doubleClickTitle == true, event.clickCount == 2,
               event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
               let window = underPointer(titleOnly: true) {
                if let sidebar, CFEqual(sidebar.element, window.element) { return }
                press = WindowPress(window: window, doubleClick: true)
                return
            }
            guard settings.snap else { return }
            guard let window = underPointer() else { return }
            if let sidebar, CFEqual(sidebar.element, window.element) { return }
            press.window = window
        case .leftMouseDragged:
            guard let drag = press.dragged(snap: settings.snap) else { return }
            if !moved {
                guard let now = ManagedWindow.frame(drag.element), now.origin != drag.rect.origin else { return }
                guard now.size == drag.rect.size else { cancelDrag(); return }
                moved = true
                zoom.forget(drag.element)
                if settings.restoreDrag, let i = history.firstIndex(where: { CFEqual($0.element, drag.element) }) {
                    let old = history.remove(at: i)
                    var restored = old.rect
                    restored.origin = CGPoint(x: cursor.x - old.rect.width * min(1, max(0, (cursor.x - now.minX) / now.width)),
                                              y: cursor.y - min(24, now.height / 2))
                    _ = drag.apply(restored)
                    press.window = ManagedWindow(drag.element, ignored: settings.ignored) ?? drag
                }
            }
            let point = cursor
            guard !settings.holdOption || event.modifierFlags.contains(.option),
                  let display = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }),
                  let zone = WindowLayout.zone(point, screen: WindowLayout.flip(display.frame, top: top), edge: settings.edge, sixths: settings.snapSixths == true)
            else { bottomOrigin = nil; pending = nil; panel?.orderOut(nil); return }
            guard let id = snapCommand(zone),
                  let rect = WindowLayout.target(id, rect: drag.rect, screen: usable(WindowLayout.flip(display.visibleFrame, top: top)), settings: settings)
            else { pending = nil; panel?.orderOut(nil); return }
            if pending != rect { preview(rect); pending = rect }
        case .leftMouseUp:
            defer { cancelDrag() }
            if press.doubleClick, let doubleClick = press.window {
                // Дать приложению завершить собственную обработку и не отменять его изменение размера.
                DispatchQueue.main.async { [weak self] in self?.toggleMaximize(doubleClick) }
                return
            }
            if let drag = press.window, let pending, !settings.holdOption || event.modifierFlags.contains(.option) { put(drag, pending) }
        default: break
        }
    }

    private func snapCommand(_ zone: String) -> String? {
        if zone.hasPrefix("grid-3-2-") { bottomOrigin = nil; return zone }
        if zone == "down", let origin = bottomOrigin {
            return settings.zones[origin == "downLeft" ? "fromLeft" : "fromRight"]
        }
        bottomOrigin = ["downLeft", "downRight"].contains(zone) ? zone : nil
        return settings.zones[zone]
    }

    private func preview(_ rect: CGRect) {
        if panel == nil {
            let overlay = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            overlay.ignoresMouseEvents = true
            overlay.level = .floating
            overlay.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .transient]
            overlay.isOpaque = false
            overlay.backgroundColor = .clear
            overlay.contentView?.wantsLayer = true
            overlay.contentView?.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.18).cgColor
            overlay.contentView?.layer?.borderColor = NSColor.controlAccentColor.cgColor
            overlay.contentView?.layer?.borderWidth = 3
            overlay.contentView?.layer?.cornerRadius = 14
            panel = overlay
        }
        if settings.haptics == true {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        let frame = WindowLayout.flip(rect, top: top)
        if settings.animatePreview == true, panel?.isVisible == true, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.1
                panel?.animator().setFrame(frame, display: true)
            }
        } else {
            panel?.setFrame(frame, display: true)
        }
        panel?.orderFrontRegardless()
    }
}
