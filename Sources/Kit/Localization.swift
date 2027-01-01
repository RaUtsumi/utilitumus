import SwiftUI
import os

enum InterfaceLanguage: String, CaseIterable {
    case russian = "ru", english = "en", spanish = "es"

    static let key = "Interface.Language"
    var name: String {
        switch self {
        case .russian: "Русский"
        case .english: "English"
        case .spanish: "Español"
        }
    }

    static func stored() -> Self {
        let value = Kit.defaults.string(forKey: key)
        if value == "zh-Hans" {
            Kit.defaults.set(russian.rawValue, forKey: key)
        }
        return Self(rawValue: value ?? "") ?? .russian
    }

    // Russian is the source. Keep EN and ES at their original indices in older tables.
    func translate(_ source: String, in table: [String: [String]]) -> String {
        let index: Int
        switch self {
        case .russian: return source
        case .english: index = 0
        case .spanish: index = 1
        }
        guard let row = table[source], row.indices.contains(index), !row[index].isEmpty else { return source }
        return row[index]
    }

    static func load(_ directory: URL) -> [String: [String]] {
        var table = [String: [String]]()
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for url in files.sorted(by: { $0.path < $1.path }) where url.pathExtension == "json" {
            guard let data = try? Data(contentsOf: url),
                  let rows = try? JSONDecoder().decode([String: [String]].self, from: data) else { continue }
            table.merge(rows) { first, _ in first }
        }
        return table
    }
}

// Track reads inside SwiftUI bodies without recreating the window or discarding edits.
@Observable final class InterfaceStrings: Sendable {
    static let shared = InterfaceStrings()
    private static let table = InterfaceLanguage.load(Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Translations"))
    private let current = OSAllocatedUnfairLock(initialState: InterfaceLanguage.stored())

    var language: InterfaceLanguage {
        get {
            access(keyPath: \.language)
            return current.withLock { $0 }
        }
        set {
            // Observation callbacks must run outside the lock so they can read the current value.
            withMutation(keyPath: \.language) { current.withLock { $0 = newValue } }
        }
    }

    func text(_ source: String) -> String {
        let current = language
        return current == .russian ? source : current.translate(source, in: Self.table)
    }
}

/// Only for product copy. Never pass user data, persisted identifiers or wire values here.
func localizedUI(_ source: String) -> String { InterfaceStrings.shared.text(source) }

struct LanguagePicker: View {
    @AppStorage(InterfaceLanguage.key, store: Kit.defaults) private var language = InterfaceLanguage.russian

    var body: some View {
        Picker(selection: $language) {
            ForEach(InterfaceLanguage.allCases, id: \.self) { option in
                Text(verbatim: option.name).tag(option)
            }
        } label: {
            Label(localizedUI("Язык интерфейса"), systemImage: "globe")
        }
        .pickerStyle(.menu)
        .fixedSize()
    }
}

/// Substitutions are never parsed again, even when a window title contains "%@".
func localizedFormat(_ source: String, _ values: String...) -> String {
    let parts = localizedUI(source).components(separatedBy: "%@")
    guard parts.count == values.count + 1 else { return source }
    return zip(values, parts.dropFirst()).reduce(parts[0]) { $0 + $1.0 + $1.1 }
}
