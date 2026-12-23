import AppKit
import ApplicationServices

enum MenubarAccessibility {
    struct Owner: Sendable {
        let pid: pid_t
        let name: String
    }

    @MainActor static func scan() async -> [MenubarIcon] {
        let owners = NSWorkspace.shared.runningApplications.compactMap { app -> Owner? in
            guard app.processIdentifier > 0, app.processIdentifier != getpid(),
                  !app.isTerminated, let name = app.localizedName else { return nil }
            return Owner(pid: app.processIdentifier, name: String(name.prefix(80)))
        }
        return await Task.detached(priority: .userInitiated) {
            owners.flatMap(items).sorted { $0.frame.midX < $1.frame.midX }
        }.value
    }

    private static func attribute(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node, key as CFString, &result) == .success else { return nil }
        return result
    }

    private static func frame(_ node: AXUIElement) -> CGRect? {
        guard let position = attribute(node, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let size = attribute(node, kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &rect.origin),
              AXValueGetValue(size as! AXValue, .cgSize, &rect.size),
              rect.width > 1, rect.height > 1, rect.width.isFinite, rect.height.isFinite else { return nil }
        return rect
    }

    private static func items(_ owner: Owner) -> [MenubarIcon] {
        let app = AXUIElementCreateApplication(owner.pid)
        AXUIElementSetMessagingTimeout(app, 0.12)
        guard let bar = attribute(app, kAXExtrasMenuBarAttribute), CFGetTypeID(bar) == AXUIElementGetTypeID() else { return [] }
        let element = bar as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.12)
        guard let children = attribute(element, kAXChildrenAttribute) as? [AXUIElement] else { return [] }
        return children.prefix(64).enumerated().compactMap { index, child in
            AXUIElementSetMessagingTimeout(child, 0.12)
            guard let rect = frame(child) else { return nil }
            let label = (attribute(child, kAXDescriptionAttribute) as? String) ?? ""
            let name = children.count == 1 ? owner.name :
                owner.name + " · " + (label.isEmpty ? String(index + 1) : String(label.prefix(60)))
            return MenubarIcon(id: "\(owner.pid)-\(index)", pid: owner.pid, name: name, frame: rect)
        }
    }

    /// Перед нажатием проверяем владельца и рамку непосредственно под указателем.
    /// Координаты и PID приходят только из свежего снимка этой утилиты.
    @MainActor static func perform(_ drag: MenubarLayout.Drag) -> Bool {
        let rect = drag.icon.frame
        let origin = CGPoint(x: rect.midX, y: rect.midY)
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.15)
        var hit: AXUIElement?
        var pid: pid_t = 0
        guard AXIsProcessTrusted(), NSEvent.pressedMouseButtons == 0,
              AXUIElementCopyElementAtPosition(system, Float(origin.x), Float(origin.y), &hit) == .success,
              let hit, AXUIElementGetPid(hit, &pid) == .success, pid == drag.icon.pid else { return false }
        AXUIElementSetMessagingTimeout(hit, 0.15)
        // У сторонних программ под курсором бывает кнопка внутри AXMenuBarItem.
        guard let role = attribute(hit, kAXRoleAttribute) as? String,
              role == kAXMenuBarItemRole || role == kAXButtonRole,
              let hitFrame = frame(hit), rect.insetBy(dx: -1, dy: -1).contains(hitFrame), hitFrame.contains(origin),
              let source = CGEventSource(stateID: .combinedSessionState),
              let cursor = CGEvent(source: nil)?.location else { return false }
        let path: [(CGEventType, CGPoint)] = [(.leftMouseDown, origin),
            (.leftMouseDragged, CGPoint(x: origin.x + (drag.destination.x - origin.x) / 2, y: origin.y)),
            (.leftMouseDragged, drag.destination), (.leftMouseUp, drag.destination)]
        let events = path.compactMap { CGEvent(mouseEventSource: source, mouseType: $0.0, mouseCursorPosition: $0.1, mouseButton: .left) }
        guard events.count == path.count else { return false }
        // Короткая неделимая серия: даже при выключении модуля обязательно отпускаем кнопку.
        for event in events {
            event.flags = .maskCommand
            event.post(tap: .cghidEventTap)
            usleep(18000)
        }
        CGWarpMouseCursorPosition(cursor)
        return true
    }
}
