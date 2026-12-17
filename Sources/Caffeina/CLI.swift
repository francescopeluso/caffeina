import AppKit

enum CLI {
    static let bundleID = "app.caffeina.Caffeina"
    static let command = Notification.Name("\(bundleID).command")
    static let reply = Notification.Name("\(bundleID).reply")

    static let usage = """
    usage: caffeina <command>

      on                     keep awake until turned off
      off                    stop keeping awake (holds stay)
      toggle                 flip on/off
      for <minutes>          keep awake for a while
      agents                 keep awake until coding agents go idle
      hold <tag> [minutes]   hold awake for a tag (default 60, refresh by calling again)
      release <tag|all>      drop a hold
      status                 print current state
    """

    @MainActor private static var handled = Set<String>()

    @MainActor static func listen() {
        DistributedNotificationCenter.default().addObserver(forName: command, object: nil, queue: .main) { note in
            let args = note.userInfo?["args"] as? [String] ?? []
            let id = note.userInfo?["id"] as? String ?? ""
            MainActor.assumeIsolated {
                let out = handled.contains(id) ? Caffeine.shared.statusLine : run(args)
                handled.insert(id)
                DistributedNotificationCenter.default().postNotificationName(reply, object: nil, userInfo: ["id": id, "out": out], deliverImmediately: true)
            }
        }
    }

    @MainActor private static func run(_ args: [String]) -> String {
        let c = Caffeine.shared
        let arg = args.dropFirst().first
        switch args.first {
        case "on": c.set(.indefinite)
        case "off": c.set(.off)
        case "toggle": c.toggle()
        case "for":
            guard let m = arg.flatMap(Int.init), m > 0 else { return "error: for <minutes>" }
            c.keepAwake(minutes: m)
        case "agents": c.untilAgentsFinish()
        case "hold":
            guard let tag = arg else { return "error: hold <tag> [minutes]" }
            let m = args.dropFirst(2).first.flatMap(Int.init) ?? 60
            c.hold(tag, ttl: TimeInterval(max(m, 1) * 60))
        case "release":
            guard let tag = arg else { return "error: release <tag|all>" }
            c.release(tag)
        case "status": break
        default: return usage
        }
        return c.statusLine
    }

    private final class Box: @unchecked Sendable { var out: String? }

    @MainActor static func main(_ args: [String]) -> Int32 {
        guard let first = args.first, !["help", "-h", "--help"].contains(first) else {
            print(usage)
            return 0
        }
        if NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty {
            if first == "release" { return 0 }
            guard first != "status", first != "off" else { print("off"); return 0 }
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
                FileHandle.standardError.write("caffeina: Caffeina.app not found\n".data(using: .utf8)!)
                return 1
            }
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = false
            NSWorkspace.shared.openApplication(at: url, configuration: cfg)
        }

        let id = UUID().uuidString
        let box = Box()
        let center = DistributedNotificationCenter.default()
        let token = center.addObserver(forName: reply, object: nil, queue: .main) { note in
            guard note.userInfo?["id"] as? String == id else { return }
            box.out = note.userInfo?["out"] as? String
        }
        let deadline = Date().addingTimeInterval(6)
        var nextPost = Date.distantPast
        while box.out == nil, Date() < deadline {
            if Date() >= nextPost {
                center.postNotificationName(command, object: nil, userInfo: ["args": args, "id": id], deliverImmediately: true)
                nextPost = Date().addingTimeInterval(1)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        center.removeObserver(token)
        guard let out = box.out else {
            FileHandle.standardError.write("caffeina: no answer from Caffeina.app\n".data(using: .utf8)!)
            return 1
        }
        if !["hold", "release"].contains(first) || out.hasPrefix("error") { print(out) }
        return out.hasPrefix("error") || out.hasPrefix("usage") ? 2 : 0
    }
}
