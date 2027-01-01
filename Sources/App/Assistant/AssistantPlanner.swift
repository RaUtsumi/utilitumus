import Foundation

enum AssistantError: Error { case missing, login, failed, unsupported, unavailable, unconfirmed, limit }

struct AssistantPlan: Codable, Equatable, Sendable {
    enum Action: String, Codable, CaseIterable {
        case open, enable, disable, pin, unpin, settings, store, theme, brightness, link, unsupported
    }
    let action: Action
    let target: String
    static let themes = ["graphite", "dusk", "calm", "vivid", "midnight"]

    func validate(request: String, ids: [String]) throws {
        switch action {
        case .open, .enable, .disable, .pin, .unpin:
            guard ids.contains(target) else { throw AssistantError.unsupported }
        case .settings, .store:
            guard target.isEmpty else { throw AssistantError.unsupported }
        case .theme:
            guard Self.themes.contains(target) else { throw AssistantError.unsupported }
        case .brightness:
            guard let n = Int(target), String(n) == target, (10...100).contains(n),
                  ids.contains("brightness") else { throw AssistantError.unsupported }
        case .link:
            guard request.split(whereSeparator: { $0.isWhitespace }).contains(Substring(target)),
                  target.hasPrefix("https://"), target.utf8.allSatisfy({ (33...126).contains($0) }),
                  let url = URL(string: target, encodingInvalidCharacters: false),
                  url.user == nil, url.password == nil, url.host?.isEmpty == false,
                  url.absoluteString == target else { throw AssistantError.unsupported }
        case .unsupported: throw AssistantError.unsupported
        }
    }
}

enum AssistantPlanner {
    static func plan(_ request: String, ids: [String]) async throws -> AssistantPlan {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let paths = [home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "/Applications/Codex.app/Contents/Resources"]
        guard let exe = paths.map({ $0 + "/codex" }).first(where: fm.isExecutableFile(atPath:)) else {
            throw AssistantError.missing
        }
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: dir) }
        let env = ["PATH": (paths + ["/usr/bin","/bin"]).joined(separator: ":"), "HOME": home, "TMPDIR": dir.path]
        func run(_ args: [String], input: String = "", seconds: Int) async throws -> String {
            try Task.checkCancellation()
            let p = Process()
            p.executableURL = URL(fileURLWithPath: exe)
            p.currentDirectoryURL = dir
            p.environment = env
            p.arguments = args
            let stdin = dir.appendingPathComponent("input")
            let stdout = dir.appendingPathComponent("output")
            try Data(input.utf8).write(to: stdin)
            try Data().write(to: stdout)
            let output = try FileHandle(forWritingTo: stdout)
            p.standardInput = try FileHandle(forReadingFrom: stdin)
            p.standardOutput = output
            p.standardError = output
            try p.run()
            defer { if p.isRunning { p.terminate() } }
            for _ in 0..<(seconds * 10) {
                if !p.isRunning {
                    guard p.terminationStatus == 0 else { throw AssistantError.failed }
                    return input.isEmpty ? try String(contentsOf: stdout, encoding: .utf8) : ""
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            throw AssistantError.failed
        }
        guard let login = try? await run(["login", "status"], seconds: 8),
              login.contains("Logged in using ChatGPT") else { throw AssistantError.login }
        let schema: [String: Any] = [
            "type": "object", "additionalProperties": false, "required": ["action","target"],
            "properties": ["action": ["type": "string", "enum": AssistantPlan.Action.allCases.map(\.rawValue)],
                           "target": ["type": "string"]]
        ]
        try JSONSerialization.data(withJSONObject: schema).write(to: dir.appendingPathComponent("schema.json"))
        let prompt = """
        Classify a single Utilitumus command. Do not use tools or execute anything.
        open/enable/disable/pin/unpin target exactly one utility ID: \(ids.joined(separator: ", ")).
        load=System Load, awake=Stay Awake, speak=Read Aloud, power=Battery, menubar=Menu Bar.
        pin/unpin controls a utility's menu bar icon. settings/store open Center pages with empty target.
        theme sets the Center theme to \(AssistantPlan.themes.joined(separator: ", ")).
        brightness sets ALL displays only, target integer percent 10-100 as a string.
        link opens an exact, whitespace-delimited https URL in the default handler only.
        For ambiguous, multiple, unsupported or unsafe instructions return unsupported and empty target.
        Never substitute enabling a utility for configuring it. User command follows as JSON:
        """ + String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        _ = try await run(["exec","--ignore-user-config","--ignore-rules","--ephemeral","--skip-git-repo-check",
                           "--sandbox","read-only","--disable","shell_tool","--web-search","disabled","--no-subagents",
                           "--output-schema","schema.json","-o","result.json","-"], input: prompt, seconds: 60)
        let data = try Data(contentsOf: dir.appendingPathComponent("result.json"))
        let plan = try JSONDecoder().decode(AssistantPlan.self, from: data)
        try plan.validate(request: request, ids: ids)
        return plan
    }
}
