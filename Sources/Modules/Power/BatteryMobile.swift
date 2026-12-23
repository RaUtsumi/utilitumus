import Foundation
import CryptoKit

// MobileDevice — необязательный системный компонент. Отдельный процесс ограничивает
// время ответа и изолирует изменения ABI. Сопряжение и пароль остаются за Finder.
enum BatteryMobile {
    typealias Pointer = UnsafeMutableRawPointer
    typealias Call = @convention(c) (Pointer) -> Int32
    typealias Value = @convention(c) (Pointer, CFString?, CFString?) -> Unmanaged<CFTypeRef>?
    typealias Callback = @convention(c) (Pointer, Pointer?) -> Void
    typealias Subscribe = @convention(c) (Callback, UInt32, UInt32, Pointer?, UnsafeMutablePointer<Pointer?>) -> Int32
    typealias Start = @convention(c) (Pointer, CFString, CFDictionary?, UnsafeMutablePointer<Pointer?>) -> Int32
    typealias Send = @convention(c) (Pointer, CFDictionary, Int) -> Int32
    typealias Receive = @convention(c) (Pointer, UnsafeMutablePointer<Unmanaged<CFTypeRef>?>, Pointer?) -> Int32
    typealias Properties = BatteryReader.Properties

    static let library = dlopen("/System/Library/PrivateFrameworks/MobileDevice.framework/MobileDevice", RTLD_LOCAL | RTLD_LAZY)
    static func symbol<T>(_ name: String, _ type: T.Type) -> T? {
        guard let library, let address = dlsym(library, name) else { return nil }
        return unsafeBitCast(address, to: T.self)
    }

    private static func diagnostics(_ device: Pointer) -> Properties? {
        guard let start = symbol("AMDeviceSecureStartService", Start.self),
              let send = symbol("AMDServiceConnectionSendMessage", Send.self),
              let receive = symbol("AMDServiceConnectionReceiveMessage", Receive.self),
              let invalidate = symbol("AMDServiceConnectionInvalidate", Call.self) else { return nil }
        var service: Pointer?
        guard start(device, "com.apple.mobile.diagnostics_relay" as CFString, nil, &service) == 0, let service else { return nil }
        defer { _ = invalidate(service) }
        for entry in ["AppleSmartBattery", "AppleARMPMUCharger"] {
            let request = ["Request": "IORegistry", "EntryClass": entry] as CFDictionary
            var response: Unmanaged<CFTypeRef>?
            guard send(service, request, 100) == 0, receive(service, &response, nil) == 0,
                  let body = response?.takeRetainedValue() as? Properties, let diagnostics = body["Diagnostics"] as? Properties,
                  let data = diagnostics["IORegistry"] as? Properties, !data.isEmpty else { continue }
            return data
        }
        return nil
    }

    private static func read(_ device: Pointer) -> BatteryDevice? {
        guard let connect = symbol("AMDeviceConnect", Call.self), let disconnect = symbol("AMDeviceDisconnect", Call.self),
              let paired = symbol("AMDeviceIsPaired", Call.self), let start = symbol("AMDeviceStartSession", Call.self),
              let stop = symbol("AMDeviceStopSession", Call.self), let copy = symbol("AMDeviceCopyValue", Value.self),
              connect(device) == 0 else { return nil }
        defer { _ = disconnect(device) }
        guard paired(device) == 1, start(device) == 0 else { return nil }
        defer { _ = stop(device) }
        func field(_ key: String) -> String? { copy(device, nil, key as CFString)?.takeRetainedValue() as? String }
        guard let serial = field("UniqueDeviceID"), let model = field("ProductType"),
              model.hasPrefix("iPhone") || model.hasPrefix("iPad") else { return nil }
        let id = SHA256.hash(data: Data(serial.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        var data = copy(device, "com.apple.mobile.battery" as CFString, nil)?.takeRetainedValue() as? Properties ?? [:]
        if let extra = diagnostics(device) { data.merge(extra) { _, value in value } }
        var result = BatteryReader.parse(data, id: id, name: String((field("DeviceName") ?? model).prefix(64)))
        result.details["Модель"] = model
        result.details["Версия системы"] = field("ProductVersion")
        if let interface = symbol("AMDeviceGetInterfaceType", Call.self) {
            result.details["Подключение"] = interface(device) == 2 ? "Wi-Fi" : "USB"
        }
        if result.sample.level == nil { result.source = "Нет данных о заряде" }
        return result
    }

    private final class Scan {
        var devices = [String: BatteryDevice]()
    }

    static func child() {
        guard !Kit.standRefuses("Поиск iPhone и iPad") else { exit(1) }
        alarm(15)
        guard let subscribe = symbol("AMDeviceNotificationSubscribe", Subscribe.self) else { exit(1) }
        let scan = Scan()
        var token: Pointer?
        let callback: Callback = { info, context in
            guard info.load(fromByteOffset: MemoryLayout<Pointer>.size, as: UInt32.self) == 1,
                  let context, let device = info.load(as: Pointer?.self), let result = BatteryMobile.read(device) else { return }
            Unmanaged<Scan>.fromOpaque(context).takeUnretainedValue().devices[result.id] = result
        }
        guard subscribe(callback, 0, 0, Unmanaged.passUnretained(scan).toOpaque(), &token) == 0 else { exit(1) }
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        guard let data = try? JSONEncoder().encode(Array(scan.devices.values)) else { exit(1) }
        FileHandle.standardOutput.write(data)
        exit(0)
    }

    static func scan() -> [BatteryDevice]? {
        guard !Kit.standRefuses("Поиск iPhone и iPad") else { return nil }
        guard let url = Bundle.main.executableURL else { return nil }
        let process = Process(), pipe = Pipe()
        process.executableURL = url
        process.arguments = ["--battery-scan"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return try? JSONDecoder().decode([BatteryDevice].self, from: data)
    }
}
