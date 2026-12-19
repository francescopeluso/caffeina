import AppKit
import UserNotifications

@MainActor
final class Updater {
    static let shared = Updater()
    static let releases = URL(string: "https://github.com/francescopeluso/caffeina/releases/latest")!
    private static let api = URL(string: "https://api.github.com/repos/francescopeluso/caffeina/releases/latest")!

    let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    private var timer: Timer?
    private var checking = false

    private struct Release: Decodable {
        let tag_name: String
        let html_url: URL
    }

    func schedule(_ enabled: Bool) {
        timer?.invalidate()
        timer = nil
        guard enabled, current != nil else { return }
        let t = Timer(timeInterval: 24 * 3600, repeats: true) { _ in
            MainActor.assumeIsolated { Updater.shared.check(manual: false) }
        }
        t.tolerance = 3600
        RunLoop.main.add(t, forMode: .common)
        timer = t
        check(manual: false)
    }

    func check(manual: Bool) {
        guard !checking else { return }
        checking = true
        Task {
            defer { checking = false }
            do {
                var request = URLRequest(url: Self.api)
                request.setValue("Caffeina", forHTTPHeaderField: "User-Agent")
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
                let (data, _) = try await URLSession.shared.data(for: request)
                let release = try JSONDecoder().decode(Release.self, from: data)
                let latest = release.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
                let newer = Self.isNewer(latest, than: current ?? "0")
                if manual { alert(newer ? release : nil, version: latest) }
                else if newer { notify(release, version: latest) }
            } catch {
                if manual { alert(error: error) }
            }
        }
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }
        let y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l > r }
        }
        return false
    }

    private func notify(_ release: Release, version: String) {
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: "notifiedVersion") != version else { return }
        defaults.set(version, forKey: "notifiedVersion")
        let content = UNMutableNotificationContent()
        content.title = "Caffeina \(version) is available"
        content.body = "Click to download it from GitHub."
        content.userInfo = ["url": release.html_url.absoluteString]
        let center = UNUserNotificationCenter.current()
        Task {
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            try? await center.add(UNNotificationRequest(identifier: "update-\(version)", content: content, trigger: nil))
        }
    }

    private func alert(_ release: Release?, version: String) {
        let a = NSAlert()
        if let release {
            a.messageText = "Caffeina \(version) is available"
            a.informativeText = "You have \(current ?? "an older version"). Download the new version from GitHub and drag it to Applications."
            a.addButton(withTitle: "Download")
            a.addButton(withTitle: "Later")
            NSApp.activate()
            if a.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(release.html_url) }
        } else {
            a.messageText = "You’re up to date"
            a.informativeText = "Caffeina \(current ?? version) is the latest version."
            NSApp.activate()
            a.runModal()
        }
    }

    private func alert(error: Error) {
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = "Couldn’t check for updates"
        a.informativeText = error.localizedDescription
        NSApp.activate()
        a.runModal()
    }
}
