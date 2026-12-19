import AppKit
import SwiftUI
import UserNotifications

@main
@MainActor
enum Main {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if let first = args.first, !first.hasPrefix("-") {
            exit(CLI.main(args))
        }
        UserDefaults.standard.register(defaults: ["NSFullScreenMenuItemEverywhere": false])
        CaffeinaApp.main()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        Caffeine.shared.start()
        IconAnimator.shared.start()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        SettingsWindow.show()
        return false
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let link = response.notification.request.content.userInfo["url"] as? String, let url = URL(string: link) else { return }
        await MainActor.run { _ = NSWorkspace.shared.open(url) }
    }
}

struct CaffeinaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            PanelView().environment(Caffeine.shared)
        } label: {
            StatusLabel(caffeine: .shared, icon: .shared)
        }
        .menuBarExtraStyle(.window)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Caffeina") { About.show() }
                Button("Check for Updates…") { Updater.shared.check(manual: true) }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { SettingsWindow.show() }.keyboardShortcut(",")
            }
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .toolbar) {}
            CommandGroup(replacing: .sidebar) {}
            CommandGroup(replacing: .help) {
                Button("Caffeina on GitHub") { NSWorkspace.shared.open(About.repo) }
            }
        }
    }
}

struct StatusLabel: View {
    let caffeine: Caffeine
    let icon: IconAnimator

    var body: some View {
        HStack(spacing: 4) {
            Image(nsImage: Bean.image(level: icon.level))
            if caffeine.showCountdown, let left = caffeine.remaining {
                Text(Format.short(left)).monospacedDigit()
            }
        }
        .accessibilityLabel(caffeine.isAwake ? "Caffeina, awake" : "Caffeina, off")
    }
}

@MainActor @Observable
final class IconAnimator {
    static let shared = IconAnimator()
    private(set) var level = 0.0
    @ObservationIgnored private var from = 0.0
    @ObservationIgnored private var target = 0.0
    @ObservationIgnored private var began = Date()
    @ObservationIgnored private var timer: Timer?

    func start() {
        level = Caffeine.shared.isAwake ? 1 : 0
        target = level
        observe()
    }

    private func observe() {
        let awake = withObservationTracking { Caffeine.shared.isAwake } onChange: {
            DispatchQueue.main.async { IconAnimator.shared.observe() }
        }
        animate(to: awake ? 1 : 0)
    }

    private func animate(to value: Double) {
        guard value != target else { return }
        from = level
        target = value
        began = Date()
        timer?.invalidate()
        let t = Timer(timeInterval: 1 / 30, repeats: true) { _ in
            MainActor.assumeIsolated { IconAnimator.shared.frame() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func frame() {
        let p = min(1, Date().timeIntervalSince(began) / 0.6)
        let eased = 1 - pow(1 - p, 3)
        level = from + (target - from) * eased
        if p >= 1 {
            level = target
            timer?.invalidate()
            timer = nil
        }
    }
}

enum Format {
    static func short(_ t: TimeInterval) -> String {
        let m = Int((t / 60).rounded(.up))
        return m >= 60 ? "\(m / 60)h\(m % 60 == 0 ? "" : String(format: "%02d", m % 60))" : "\(m)m"
    }

    static func long(_ t: TimeInterval) -> String {
        Duration.seconds(max(60, (t / 60).rounded(.up) * 60))
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    static func countdown(_ t: TimeInterval) -> String {
        let s = Int(t.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    static func clock(_ d: Date) -> String {
        d.formatted(date: .omitted, time: .shortened)
    }

    static func preset(_ minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide))
            .capitalized
    }
}

@MainActor
enum About {
    static let repo = URL(string: "https://github.com/francescopeluso/caffeina")!

    static func show() {
        let center = NSMutableParagraphStyle()
        center.alignment = .center
        let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        let credits = NSMutableAttributedString(string: "Keeps your Mac awake until your coding agents finish.\n", attributes: [
            .font: font, .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: center,
        ])
        credits.append(NSAttributedString(string: "github.com/francescopeluso/caffeina", attributes: [
            .font: font, .link: repo, .paragraphStyle: center,
        ]))
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits, .applicationVersion: Updater.shared.current ?? "dev", .version: ""])
    }
}
