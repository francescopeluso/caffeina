import Darwin

struct AgentWatch {
    static let defaultNames = ["claude", "codex", "antigravity", "opencode", "pi", "aider", "gemini", "cursor-agent", "amp", "goose", "crush", "qwen", "droid"]
    static let aliases = [
        "language_server_macos_arm": "antigravity", "language_server_macos_x64": "antigravity",
        "language_server": "antigravity", "agy": "antigravity",
    ]
    static let busyCPU = 0.02

    var names: Set<String>
    private var identity: [pid_t: (start: UInt64, agent: String?)] = [:]
    private var lastCPU: [pid_t: UInt64] = [:]
    private var lastSample: UInt64 = 0
    private let timebase: Double = {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        return Double(tb.numer) / Double(tb.denom)
    }()

    init(names: [String]) { self.names = Set(names) }

    struct Sample { var running: Set<String>; var busy: Set<String> }

    mutating func sample() -> Sample {
        var parent: [pid_t: pid_t] = [:]
        var roots: [pid_t: String] = [:]
        var seen = Set<pid_t>()
        for pid in Self.allPids() {
            var info = proc_bsdinfo()
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 else { continue }
            seen.insert(pid)
            parent[pid] = pid_t(info.pbi_ppid)
            let start = info.pbi_start_tvsec &* 1_000_000 &+ info.pbi_start_tvusec
            if identity[pid]?.start != start {
                identity[pid] = (start, Self.agentName(pid, in: names))
            }
            if let agent = identity[pid]?.agent { roots[pid] = agent }
        }
        identity = identity.filter { seen.contains($0.key) }

        var owner: [pid_t: String] = roots
        func resolve(_ pid: pid_t, depth: Int = 0) -> String? {
            if let o = owner[pid] { return o }
            guard depth < 64, let pp = parent[pid], pp > 1 else { return nil }
            let o = resolve(pp, depth: depth + 1)
            if let o { owner[pid] = o }
            return o
        }
        for pid in parent.keys { _ = resolve(pid) }

        let now = mach_absolute_time()
        let elapsed = lastSample == 0 ? 0 : Double(now - lastSample) * timebase
        lastSample = now
        var cpu: [pid_t: UInt64] = [:]
        var load: [String: Double] = [:]
        for (pid, agent) in owner {
            var task = proc_taskinfo()
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &task, Int32(MemoryLayout<proc_taskinfo>.size)) > 0 else { continue }
            let total = task.pti_total_user + task.pti_total_system
            cpu[pid] = total
            if let prev = lastCPU[pid], total >= prev, elapsed > 0 {
                load[agent, default: 0] += Double(total - prev) * timebase / elapsed
            }
        }
        lastCPU = cpu
        return Sample(running: Set(roots.values), busy: Set(load.filter { $0.value >= Self.busyCPU }.keys))
    }

    mutating func reset() {
        lastCPU.removeAll()
        lastSample = 0
    }

    private static func allPids() -> [pid_t] {
        let count = proc_listallpids(nil, 0)
        guard count > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(count) + 64)
        let n = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
        return Array(pids.prefix(Int(max(n, 0)))).filter { $0 > 0 }
    }

    private static let interpreters: Set<String> = ["node", "bun", "deno", "python", "python3", "ruby"]

    private static func agentName(_ pid: pid_t, in names: Set<String>) -> String? {
        let args = arguments(pid)
        guard let first = args.first else { return nil }
        let base = { (s: String) in String(s.split(separator: "/").last ?? "") }
        if names.contains(base(first)) { return base(first) }
        if let alias = aliases[base(first)], names.contains(alias) { return alias }
        if interpreters.contains(base(first)) || base(first).hasPrefix("python"), args.count > 1 {
            let script = args[1]
            if names.contains(base(script)) { return base(script) }
            return names.first { script.contains("/\($0)/") || script.contains("\($0)-code") || script.contains("/@\($0)") }
        }
        return nil
    }

    private static func arguments(_ pid: pid_t) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return [] }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0 else { return [] }
        let argc = Int(buf.withUnsafeBytes { $0.load(as: Int32.self) })
        var i = MemoryLayout<Int32>.size
        while i < size, buf[i] != 0 { i += 1 }
        while i < size, buf[i] == 0 { i += 1 }
        var out: [String] = []
        while out.count < min(argc, 2), i < size {
            let start = i
            while i < size, buf[i] != 0 { i += 1 }
            out.append(String(decoding: buf[start..<i], as: UTF8.self))
            i += 1
        }
        return out
    }
}
