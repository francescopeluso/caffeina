import AppKit
import IOKit.ps
import Observation
import ServiceManagement
import UserNotifications

enum Session: Equatable {
    case off
    case indefinite
    case until(Date, total: TimeInterval)
    case agents(since: Date)
}

enum Reason: Equatable {
    case session(Session)
    case held([String])
    case power
    case app(String)
}

@MainActor @Observable
final class Caffeine {
    static let shared = Caffeine()
    static let graceOptions = [1, 2, 5, 10, 15]
    static let presets = [15, 30, 60, 120, 240]

    private(set) var session: Session = .off
    private(set) var holds: [String: Date] = [:]
    private(set) var runningAgents: Set<String> = []
    private(set) var busyAgents: Set<String> = []
    private(set) var onPower = false
    private(set) var triggerApp: String?
    private(set) var now = Date()

    var keepDisplay: Bool { didSet { save(); apply() } }
    var autoOnPower: Bool { didSet { save(); apply() } }
    var autoApps: [String] { didSet { save(); refreshApps() } }
    var showCountdown: Bool { didSet { save() } }
    var hotkeyEnabled: Bool { didSet { save(); Hotkey.shared.isEnabled = hotkeyEnabled } }
    var agentNames: [String] { didSet { save(); watch.names = Set(agentNames) } }
    var agentGraceMinutes: Int { didSet { save() } }
    var checkForUpdates: Bool { didSet { save(); Updater.shared.schedule(checkForUpdates) } }
    var agentGrace: TimeInterval { TimeInterval(agentGraceMinutes * 60) }
    var launchAtLogin = SMAppService.mainApp.status == .enabled {
        didSet {
            guard launchAtLogin != (SMAppService.mainApp.status == .enabled) else { return }
            try? launchAtLogin ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private var assertion = Assertion()
    private var watch: AgentWatch
    private(set) var lastAgentActivity = Date()
    private var nextSample = Date.distantPast
    private var tick: Timer?
    private var powerSource: CFRunLoopSource?
    private let defaults = UserDefaults.standard

    private init() {
        defaults.register(defaults: [
            "keepDisplay": true, "autoOnPower": false, "autoApps": [String](),
            "showCountdown": true, "hotkeyEnabled": true, "agentNames": AgentWatch.defaultNames,
            "agentGraceMinutes": 2, "checkForUpdates": true,
        ])
        keepDisplay = defaults.bool(forKey: "keepDisplay")
        autoOnPower = defaults.bool(forKey: "autoOnPower")
        autoApps = defaults.stringArray(forKey: "autoApps") ?? []
        showCountdown = defaults.bool(forKey: "showCountdown")
        hotkeyEnabled = defaults.bool(forKey: "hotkeyEnabled")
        agentGraceMinutes = defaults.integer(forKey: "agentGraceMinutes")
        checkForUpdates = defaults.bool(forKey: "checkForUpdates")
        let seen = Set(defaults.stringArray(forKey: "agentDefaultsSeen") ?? [])
        var names = defaults.stringArray(forKey: "agentNames") ?? AgentWatch.defaultNames
        names += AgentWatch.defaultNames.filter { !seen.contains($0) && !names.contains($0) }
        defaults.set(AgentWatch.defaultNames, forKey: "agentDefaultsSeen")
        agentNames = names
        watch = AgentWatch(names: names)
    }

    func start() {
        observePower()
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Caffeine.shared.refreshApps() } }
        }
        refreshApps()
        CLI.listen()
        Hotkey.shared.onPress = { Caffeine.shared.toggle() }
        Hotkey.shared.isEnabled = hotkeyEnabled
        Updater.shared.schedule(checkForUpdates)
        schedule()
    }

    var isAwake: Bool { assertion.isHeld }

    var reason: Reason? {
        if session != .off { return .session(session) }
        if !holds.isEmpty { return .held(holds.keys.sorted()) }
        if let triggerApp { return .app(triggerApp) }
        if autoOnPower && onPower { return .power }
        return nil
    }

    var remaining: TimeInterval? {
        guard case .until(let end, _) = session else { return nil }
        return max(0, end.timeIntervalSince(now))
    }

    var progress: Double? {
        guard case .until(_, let total) = session, let remaining else { return nil }
        return remaining / total
    }

    func toggle() { session == .off ? set(.indefinite) : set(.off) }

    func keepAwake(minutes: Int) {
        let total = TimeInterval(minutes * 60)
        set(.until(Date().addingTimeInterval(total), total: total))
    }

    func extend(minutes: Int) {
        guard case .until(let end, let total) = session else { return keepAwake(minutes: minutes) }
        let add = TimeInterval(minutes * 60)
        set(.until(max(end, Date()).addingTimeInterval(add), total: total + add))
    }

    var agentReleaseIn: TimeInterval? {
        guard case .agents = session, busyAgents.isEmpty, holds.isEmpty else { return nil }
        return max(0, agentGrace - now.timeIntervalSince(lastAgentActivity))
    }

    func untilAgentsFinish() {
        nextSample = .distantPast
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        watch.reset()
        lastAgentActivity = Date()
        set(.agents(since: Date()))
    }

    func set(_ s: Session) {
        session = s
        schedule()
        apply()
    }

    func hold(_ tag: String, ttl: TimeInterval) {
        holds[tag] = Date().addingTimeInterval(ttl)
        lastAgentActivity = Date()
        apply()
    }

    func release(_ tag: String) {
        holds[tag] = nil
        if tag == "all" { holds.removeAll() }
        apply()
    }

    private var needsAgentSampling: Bool {
        if case .agents = session { return true }
        return false
    }

    private func schedule() {
        tick?.invalidate()
        let interval: TimeInterval = needsAgentSampling || remaining != nil ? 1 : 30
        let timer = Timer(timeInterval: interval, repeats: true) { _ in
            MainActor.assumeIsolated { Caffeine.shared.step() }
        }
        timer.tolerance = interval / 5
        RunLoop.main.add(timer, forMode: .common)
        tick = timer
        step()
    }

    private func step() {
        now = Date()
        holds = holds.filter { $0.value > now }
        if let remaining, remaining <= 0 { session = .off; schedule(); return }
        if needsAgentSampling, now >= nextSample {
            nextSample = now.addingTimeInterval(5)
            let s = watch.sample()
            runningAgents = s.running
            busyAgents = s.busy
            if !busyAgents.isEmpty || !holds.isEmpty { lastAgentActivity = now }
            if now.timeIntervalSince(lastAgentActivity) > agentGrace {
                session = .off
                busyAgents = []
                notifyAgentsDone()
                schedule()
                return
            }
        }
        apply()
    }

    private func apply() {
        assertion.set(active: reason != nil, display: keepDisplay)
    }

    private func refreshApps() {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        triggerApp = autoApps.first(where: running.contains).map { id in
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { FileManager.default.displayName(atPath: $0.path) } ?? id
        }
        apply()
    }

    private func observePower() {
        readPower()
        powerSource = IOPSNotificationCreateRunLoopSource({ _ in
            MainActor.assumeIsolated { Caffeine.shared.readPower() }
        }, nil)?.takeRetainedValue()
        if let powerSource { CFRunLoopAddSource(CFRunLoopGetMain(), powerSource, .defaultMode) }
    }

    private func readPower() {
        let type = IOPSGetProvidingPowerSourceType(IOPSCopyPowerSourcesInfo()?.takeRetainedValue())?.takeUnretainedValue() as String?
        onPower = type == kIOPMACPowerKey
        apply()
    }

    private func notifyAgentsDone() {
        let content = UNMutableNotificationContent()
        content.title = "Agents finished"
        content.body = "Your Mac can sleep again."
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "agents-done", content: content, trigger: nil))
    }

    private func save() {
        defaults.set(keepDisplay, forKey: "keepDisplay")
        defaults.set(autoOnPower, forKey: "autoOnPower")
        defaults.set(autoApps, forKey: "autoApps")
        defaults.set(showCountdown, forKey: "showCountdown")
        defaults.set(hotkeyEnabled, forKey: "hotkeyEnabled")
        defaults.set(agentNames, forKey: "agentNames")
        defaults.set(agentGraceMinutes, forKey: "agentGraceMinutes")
        defaults.set(checkForUpdates, forKey: "checkForUpdates")
    }

    var statusLine: String {
        guard let reason else { return "off" }
        switch reason {
        case .session(.indefinite): return "on"
        case .session(.until(let end, _)): return "on until \(end.formatted(date: .omitted, time: .shortened))"
        case .session(.agents): return "on until agents finish (busy: \(busyAgents.sorted().joined(separator: ", ")))"
        case .session(.off): return "off"
        case .held(let tags): return "on, held by \(tags.joined(separator: ", "))"
        case .power: return "on, power adapter"
        case .app(let name): return "on, \(name) is running"
        }
    }
}
