import AppKit
import SwiftUI

@MainActor
enum SettingsWindow {
    private static var window: NSWindow?

    static func show() {
        if window == nil {
            let tabs = NSTabViewController()
            tabs.tabStyle = .toolbar
            tabs.addTabViewItem(tab("General", "gearshape", GeneralTab()))
            tabs.addTabViewItem(tab("Automation", "bolt", AutomationTab()))
            tabs.addTabViewItem(tab("Agents", "apple.terminal", AgentsTab()))
            let w = NSWindow(contentViewController: tabs)
            w.styleMask = [.titled, .closable]
            w.toolbarStyle = .preference
            w.isReleasedWhenClosed = false
            w.center()
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
                MainActor.assumeIsolated { _ = NSApp.setActivationPolicy(.accessory) }
            }
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        if let menu = NSApp.mainMenu, let view = menu.items.first(where: { $0.title == "View" }) { menu.removeItem(view) }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private static func tab(_ label: String, _ symbol: String, _ view: some View) -> NSTabViewItem {
        let host = NSHostingController(rootView: view.environment(Caffeine.shared).frame(width: 520))
        host.sizingOptions = .preferredContentSize
        host.title = label
        let item = NSTabViewItem(viewController: host)
        item.label = label
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        return item
    }
}

private struct GeneralTab: View {
    @Environment(Caffeine.self) private var c

    var body: some View {
        @Bindable var c = c
        Form {
            Toggle("Open at login", isOn: $c.launchAtLogin)
            Toggle("Keep display on, not just the system", isOn: $c.keepDisplay)
            Toggle("Show time left in the menu bar", isOn: $c.showCountdown)
            LabeledContent("Updates") {
                HStack {
                    Toggle("Check automatically", isOn: $c.checkForUpdates)
                    Button("Check Now") { Updater.shared.check(manual: true) }
                }
            }
            LabeledContent("Toggle shortcut") {
                Toggle(Hotkey.label, isOn: $c.hotkeyEnabled)
            }
        }
        .formStyle(.grouped)
        .frame(height: 270)
    }
}

private struct AutomationTab: View {
    @Environment(Caffeine.self) private var c
    @State private var selection: String?

    var body: some View {
        @Bindable var c = c
        Form {
            Toggle("Stay awake while on the power adapter", isOn: $c.autoOnPower)
            Section {
                List(selection: $selection) {
                    ForEach(c.autoApps, id: \.self) { id in
                        AppRow(bundleID: id).tag(id)
                    }
                }
                .frame(minHeight: 120)
                .overlay {
                    if c.autoApps.isEmpty {
                        Text("Add apps like Keynote or Zoom to stay awake while they are open.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding()
                    }
                }
                HStack {
                    Button("Add App…", action: addApp)
                    Button("Remove") {
                        c.autoApps.removeAll { $0 == selection }
                        selection = nil
                    }
                    .disabled(selection == nil)
                }
            } header: {
                Text("Stay awake while these apps are open")
            }
        }
        .formStyle(.grouped)
        .frame(height: 340)
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        let ids = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
        c.autoApps.append(contentsOf: ids.filter { !c.autoApps.contains($0) })
    }
}

private struct AppRow: View {
    let bundleID: String

    var body: some View {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        HStack(spacing: 8) {
            if let url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 18, height: 18)
            }
            Text(url.map { FileManager.default.displayName(atPath: $0.path) } ?? bundleID)
        }
    }
}

private struct AgentsTab: View {
    @Environment(Caffeine.self) private var c
    @State private var names = ""

    static let claudeHooks = """
    {
      "hooks": {
        "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "caffeina hold claude" }] }],
        "PreToolUse": [{ "hooks": [{ "type": "command", "command": "caffeina hold claude" }] }],
        "Stop": [{ "hooks": [{ "type": "command", "command": "caffeina release claude" }] }]
      }
    }
    """

    static let codexNotify = #"notify = ["caffeina", "release", "codex"]"#

    static let antigravityHooks = #"""
    {
      "caffeina": {
        "PreInvocation": [{ "type": "command", "command": "/Applications/Caffeina.app/Contents/MacOS/Caffeina hold antigravity" }],
        "Stop": [{ "type": "command", "command": "/Applications/Caffeina.app/Contents/MacOS/Caffeina release antigravity; echo '{"decision":"stop"}'" }]
      }
    }
    """#

    static let opencodePlugin = """
    export const Caffeina = async ({ $ }) => ({
      event: async ({ event }) => {
        if (event.type === "session.status" && event.properties.status.type === "busy") await $`caffeina hold opencode`.quiet().nothrow()
        if (event.type === "session.idle") await $`caffeina release opencode`.quiet().nothrow()
      },
      "tool.execute.before": async () => { await $`caffeina hold opencode`.quiet().nothrow() },
    })
    """

    static let piExtension = """
    import { execFile } from "node:child_process"
    const run = (cmd) => { execFile("caffeina", [cmd, "pi"], () => {}) }
    export default function (pi) {
      pi.on("agent_start", () => { run("hold") })
      pi.on("tool_call", () => { run("hold") })
      pi.on("agent_settled", () => { run("release") })
    }
    """

    var body: some View {
        @Bindable var c = c
        Form {
            Section {
                TextField("Process names", text: $names, prompt: Text("claude, codex, antigravity, opencode, pi"))
                    .onSubmit(commit)
                    .onAppear { names = c.agentNames.joined(separator: ", ") }
                    .onDisappear(perform: commit)
                Picker("Let the Mac sleep after", selection: $c.agentGraceMinutes) {
                    ForEach(Caffeine.graceOptions, id: \.self) { m in
                        Text(m == 1 ? "1 minute of quiet" : "\(m) minutes of quiet").tag(m)
                    }
                }
            } header: {
                Text("Watched agents")
            } footer: {
                Text("“Until agents finish” stays awake while any of these, or anything they launched, is using the CPU, and lets go once they have all been quiet for the time above. A long wait on the model uses almost no CPU: use hooks if your agents think for longer than that.")
                    .foregroundStyle(.secondary)
            }
            Section {
                Snippet(title: "Claude Code · ~/.claude/settings.json", code: Self.claudeHooks)
                Snippet(title: "Codex · ~/.codex/config.toml", code: Self.codexNotify)
                Snippet(title: "Antigravity · ~/.gemini/config/hooks.json", code: Self.antigravityHooks)
                Snippet(title: "opencode · ~/.config/opencode/plugins/caffeina.js", code: Self.opencodePlugin)
                Snippet(title: "pi · ~/.pi/agent/extensions/caffeina.js", code: Self.piExtension)
            } header: {
                Text("Hooks for exact timing")
            } footer: {
                Text("Needs the caffeina command on your PATH: ln -s /Applications/Caffeina.app/Contents/MacOS/Caffeina /usr/local/bin/caffeina")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(height: 600)
    }

    private func commit() {
        let list = names.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if !list.isEmpty, list != c.agentNames { c.agentNames = list }
    }
}

private struct Snippet: View {
    let title: String
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.callout.weight(.medium))
                Spacer()
                Button(copied ? "Copied" : "Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(code, forType: .string)
                    copied = true
                }
                .controlSize(.small)
            }
            Text(code)
                .font(.system(size: 11, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary.opacity(0.5)))
        }
    }
}
