import Foundation
import CoreGraphics
import Darwin

/// DisplayServices — необязательный API macOS. При его отсутствии остаётся программное затемнение.
struct MacBrightness {
    var read: (CGDirectDisplayID) -> Int?
    var write: (CGDirectDisplayID, Int) -> Bool

    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetLevel = @convention(c) (CGDirectDisplayID, Float) -> Int32

    static let system: MacBrightness = {
        guard let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
                                   RTLD_LOCAL | RTLD_LAZY),
              let getter = dlsym(library, "DisplayServicesGetBrightness"),
              let setter = dlsym(library, "DisplayServicesSetBrightness") else {
            return MacBrightness(read: { _ in nil }, write: { _, _ in false })
        }
        let get = unsafeBitCast(getter, to: Get.self)
        let set = unsafeBitCast(setter, to: SetLevel.self)
        return MacBrightness(read: { id in
            var value: Float = 0
            guard CGDisplayIsBuiltin(id) != 0, get(id, &value) == 0, (0...1).contains(value) else { return nil }
            return Int((value * 100).rounded())
        }, write: { id, level in
            CGDisplayIsBuiltin(id) != 0 && BrightnessState.range.contains(level) && set(id, Float(level) / 100) == 0
        })
    }()
}

/// Событие лишь просит перечитать уровень. Источник и значение берём из текущего списка экранов.
enum MacBrightnessEvents {
    static let changed = Notification.Name("Brightness.SystemLevelChanged")
    private typealias Register = @convention(c) (CGDirectDisplayID, CGDirectDisplayID, CFNotificationCallback?) -> Int32
    private typealias Unregister = @convention(c) (CGDirectDisplayID, CGDirectDisplayID) -> Int32
    private static let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
                                        RTLD_LOCAL | RTLD_LAZY)

    static func observe(_ id: CGDirectDisplayID) -> (() -> Void)? {
        guard let library,
              let start = dlsym(library, "DisplayServicesRegisterForBrightnessChangeNotifications"),
              let stop = dlsym(library, "DisplayServicesUnregisterForBrightnessChangeNotifications") else { return nil }
        let register = unsafeBitCast(start, to: Register.self)
        let unregister = unsafeBitCast(stop, to: Unregister.self)
        guard register(id, id, { _, _, _, _, _ in
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: MacBrightnessEvents.changed, object: nil)
            }
        }) == 0 else { return nil }
        return { _ = unregister(id, id) }
    }
}
