import AppKit
import Combine

@MainActor final class MenubarController: NSObject, MenubarModel {
    @Published private(set) var state = MenubarState()
    @Published private(set) var actionError: String?
    private var toggleItem: NSStatusItem?
    private var divider: NSStatusItem?
    private var operation: Task<Void, Never>?
    private var collapseTimer: Timer? { didSet { oldValue?.invalidate() } }
    private static let delayKey = "MenubarAutoCollapseSeconds"
    private static let key = "MenubarCollapsed"

    func start() {
        guard divider == nil, !Kit.standRefuses("управление строкой меню") else { return }
        // Новые значки добавляются слева. Имена восстанавливают сделанную через ⌘ расстановку.
        let button = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        button.autosaveName = "MenubarToggle"
        button.button?.target = self
        button.button?.action = #selector(toggle)
        toggleItem = button
        let edge = NSStatusBar.system.statusItem(withLength: 16)
        edge.autosaveName = "MenubarDivider"
        edge.button?.toolTip = "Перетащи с ⌘ значки влево от этой черты, чтобы скрыть их"
        divider = edge
        state.trusted = AXIsProcessTrusted()
        state.autoCollapse = MenubarDelay(rawValue: Kit.defaults.integer(forKey: Self.delayKey)) ?? .manual
        display(false)
        scheduleCollapse()
        if Kit.defaults.bool(forKey: Self.key) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, self.divider != nil, !self.state.busy, !self.state.collapsed,
                      Kit.defaults.bool(forKey: Self.key) else { return }
                self.toggle()
            }
        }
    }

    func stop() {
        collapseTimer = nil
        operation?.cancel()
        operation = nil
        for item in [divider, toggleItem].compactMap({ $0 }) { NSStatusBar.system.removeStatusItem(item) }
        divider = nil
        toggleItem = nil
        state = MenubarState()
        actionError = nil
    }

    func refreshIfNeeded() {
        guard divider != nil, !state.busy else { return }
        state.trusted = AXIsProcessTrusted()
        if !state.trusted { state.entries = [] }
        if state.trusted && !state.collapsed && !Kit.defaults.bool(forKey: Self.key) { send(.refresh) }
    }

    private func display(_ collapsed: Bool) {
        divider?.button?.title = collapsed ? "" : "│"
        let width = NSScreen.screens.map { $0.frame.width }.max() ?? 4096
        divider?.length = collapsed ? width + 200 : 16
        toggleItem?.button?.image = NSImage(systemSymbolName: collapsed ? "chevron.left" : "chevron.right",
                                           accessibilityDescription: collapsed ? "Показать значки" : "Свернуть группу")
    }

    private func scheduleCollapse() {
        collapseTimer = nil
        guard let interval = state.collapseInterval else { return }
        // Используем обычный режим RunLoop, без событий отслеживания меню.
        collapseTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.state.collapseInterval != nil else { return }
                self.changeVisibility()
            }
        }
    }

    @objc private func toggle() {
        guard !state.busy else { return }
        changeVisibility()
    }

    private func changeVisibility() {
        collapseTimer = nil
        if !state.collapsed {
            guard let edge = divider?.button?.window, let button = toggleItem?.button?.window,
                  let screen = edge.screen, button.screen == screen,
                  MenubarLayout.canCollapse(divider: edge.frame, arrow: button.frame,
                                             available: screen.auxiliaryTopRightArea ?? screen.frame) else {
                state.notice = "Освободи место для черты и стрелки. Удерживая ⌘, перетащи стрелку вправо от черты."
                return
            }
        }
        state.collapsed.toggle()
        Kit.defaults.set(state.collapsed, forKey: Self.key)
        display(state.collapsed)
        scheduleCollapse()
        state.notice = nil
    }

    func send(_ action: MenubarAction) {
        actionError = nil
        guard divider != nil, !state.busy else { actionError = "Утилита выключена или занята"; return }
        state.trusted = AXIsProcessTrusted()
        switch action {
        case .requestAccess:
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        case .toggle: toggle()
        case let .setAutoCollapse(delay):
            Kit.defaults.set(delay.rawValue, forKey: Self.delayKey)
            state.autoCollapse = delay
            scheduleCollapse()
        case .refresh, .move:
            guard state.trusted else { state.entries = []; state.notice = "Разреши универсальный доступ."; return }
            state.busy = true
            scheduleCollapse()
            state.notice = nil
            if state.collapsed { display(false) }
            operation = Task { [weak self] in await self?.update(action) }
        }
    }

    private func layout() async -> MenubarLayout? {
        let icons = await MenubarAccessibility.scan()
        guard !Task.isCancelled, let screen = NSScreen.screens.first,
              let window = divider?.button?.window, window.screen == screen else { return nil }
        let safe = screen.auxiliaryTopRightArea ?? screen.frame
        let rail = CGRect(x: safe.minX, y: 0, width: safe.width, height: max(screen.safeAreaInsets.top, NSStatusBar.system.thickness))
        var edge = window.frame
        edge.origin.y = screen.frame.maxY - edge.maxY
        guard rail.contains(CGPoint(x: edge.midX, y: edge.midY)) else { return nil }
        return MenubarLayout(rail: rail, divider: edge, icons: icons.filter {
            rail.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY))
        })
    }

    private func update(_ action: MenubarAction) async {
        defer {
            if !Task.isCancelled {
                display(state.collapsed)
                state.busy = false
                scheduleCollapse()
                operation = nil
            }
        }
        if state.collapsed { try? await Task.sleep(for: .milliseconds(350)) }
        guard !Task.isCancelled else { return }
        guard let before = await layout() else {
            if !Task.isCancelled { state.entries = []; state.notice = "Освободи место для черты на основном экране и обнови список." }
            return
        }
        let previous = state.entries
        state.entries = before.entries
        guard case let .move(id, direction) = action else {
            if state.entries.isEmpty { state.notice = "Видимых значков с доступом нет. Используй перетаскивание с ⌘." }
            return
        }
        guard before.entries == previous, let drag = before.drag(id: id, direction: direction),
              MenubarAccessibility.perform(drag) else {
            state.notice = "Расположение изменилось или значок недоступен. Проверь список и попробуй с ⌘."
            return
        }
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        guard let after = await layout() else {
            if !Task.isCancelled { state.entries = []; state.notice = "Обнови список для проверки результата." }
            return
        }
        state.entries = after.entries
        guard drag.succeeded(in: after) else {
            state.notice = "macOS не подтвердила перенос. Попробуй перетащить значок с ⌘."
            return
        }
        if direction == .hide && !state.collapsed { changeVisibility() }
    }
}
