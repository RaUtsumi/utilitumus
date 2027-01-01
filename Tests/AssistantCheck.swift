import Foundation

@main struct AssistantCheck {
    static func main() async throws {
        let ids = "sound load fans mixer browser voice clipboard keyboard awake speak windows menubar power brightness".components(separatedBy: " ")
        func check(_ action: AssistantPlan.Action, _ target: String, _ valid: Bool, request: String = "") {
            let plan = AssistantPlan(action: action, target: target)
            do {
                try plan.validate(request: request, ids: ids)
                precondition(valid, "Invalid plan accepted: \(plan)")
            } catch { precondition(!valid, "Valid plan rejected: \(plan)") }
        }
        for action in [AssistantPlan.Action.open,.enable,.disable,.pin,.unpin] {
            for id in ids { check(action, id, true) }
            for bad in ["", "all", "shell", "fans;open", "bots"] { check(action, bad, false) }
        }
        check(.store, "", true)
        check(.settings, "", true)
        check(.settings, "delete", false)
        check(.theme, "graphite", true)
        check(.theme, "custom", false)
        check(.unsupported, "", false)
        for n in [9,10,60,100,101] { check(.brightness, "\(n)", (10...100).contains(n)) }
        check(.brightness, "+60", false)
        check(.link, "https://example.org/", true, request: "Open https://example.org/")
        check(.link, "https://example.org/", false, request: "Open https://example.org/file")
        for link in ["file:///tmp/x","javascript:alert(1)","https://user@host.org","https://", "http://example.com"] {
            check(.link, link, false, request: link)
        }
        print("OK — 14 utilities, global settings, brightness bounds and URL policy")
        if CommandLine.arguments.contains("--live") {
            for (text, expected) in [
                ("Покажи значок Fans в строке меню", AssistantPlan(action: .pin, target: "fans")),
                ("Set all displays to 60% brightness", AssistantPlan(action: .brightness, target: "60")),
                ("Открой Mixer", AssistantPlan(action: .open, target: "mixer"))
            ] {
                let plan = try await AssistantPlanner.plan(text, ids: ids)
                precondition(plan == expected)
                print("OK — \(plan.action) \(plan.target)")
            }
        }
    }
}
