import AppKit
import ServiceManagement
import SwiftUI

let supportDir = "/Library/Application Support/dexamfetamine"

// Opens Slack's "create app" page with the name and description filled in.
let slackAppLink = URL(string: "https://api.slack.com/apps?new_app=1&manifest_json=%7B%22display_information%22%3A%7B%22name%22%3A%22Dexamfetamine%22%2C%22description%22%3A%22Tells%20you%20when%20your%20Mac%27s%20battery%20is%20low%22%7D%7D")!

struct Settings: Equatable {
    var enabled = true
    var acAwake = true
    var openAwake = true
    var lidAwake = true
    var lidMinutes = 10
    var warn = true
    var warnPct = 20
    var lowSleep = true
    var sleepPct = 15

    static let minuteRange = 1...1440
    static let percentRange = 5...95

    init() {}

    init(text: String) {
        let v = parse(text)
        func flag(_ key: String, _ fallback: Bool) -> Bool { v[key].map { $0 == "1" } ?? fallback }
        func number(_ key: String, _ fallback: Int, _ range: ClosedRange<Int>) -> Int {
            guard let n = v[key].flatMap(Int.init), range.contains(n) else { return fallback }
            return n
        }
        enabled = flag("enabled", enabled)
        acAwake = flag("ac_awake", acAwake)
        openAwake = flag("open_awake", openAwake)
        lidAwake = flag("lid_awake", lidAwake)
        lidMinutes = number("lid_minutes", lidMinutes, Self.minuteRange)
        warn = flag("warn", warn)
        warnPct = number("warn_pct", warnPct, Self.percentRange)
        lowSleep = flag("low_sleep", lowSleep)
        sleepPct = number("sleep_pct", sleepPct, Self.percentRange)
    }

    var text: String {
        func b(_ value: Bool) -> Int { value ? 1 : 0 }
        return """
            enabled=\(b(enabled))
            ac_awake=\(b(acAwake))
            open_awake=\(b(openAwake))
            lid_awake=\(b(lidAwake))
            lid_minutes=\(lidMinutes)
            warn=\(b(warn))
            warn_pct=\(warnPct)
            low_sleep=\(b(lowSleep))
            sleep_pct=\(sleepPct)

            """
    }
}

func parse(_ text: String) -> [String: String] {
    var out: [String: String] = [:]
    for line in text.split(separator: "\n") {
        let parts = line.split(separator: "=", maxSplits: 1)
        if parts.count == 2 { out[String(parts[0])] = String(parts[1]) }
    }
    return out
}

struct Status {
    var awake = false
    var reason = ""
    var battery = 0
    var closedSince = 0

    init?(text: String, now: Int) {
        let v = parse(text)
        // The service refreshes this every minute, so an old one means it stopped.
        guard let time = v["time"].flatMap(Int.init), now - time < 150 else { return nil }
        awake = v["want"] == "1"
        reason = v["reason"] ?? ""
        battery = v["battery"].flatMap(Int.init) ?? 0
        closedSince = v["closed_since"].flatMap(Int.init) ?? 0
    }
}

@MainActor
final class Model: ObservableObject {
    @Published var settings: Settings { didSet { if settings != oldValue && !loading { save() } } }
    @Published var status: Status?
    @Published var hasWebhook = false
    @Published var opensAtLogin = false
    @Published var message: String?

    private let settingsPath = supportDir + "/settings.conf"
    private let webhookPath = supportDir + "/slack-webhook"
    private let statusPath = supportDir + "/status"
    private var timer: Timer?
    private var loading = false

    init() {
        settings = Settings(text: (try? String(contentsOfFile: settingsPath, encoding: .utf8)) ?? "")
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func refresh() {
        loadSettings()
        let text = (try? String(contentsOfFile: statusPath, encoding: .utf8)) ?? ""
        status = Status(text: text, now: Int(Date().timeIntervalSince1970))
        hasWebhook = !webhook.isEmpty
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    private var webhook: String {
        ((try? String(contentsOfFile: webhookPath, encoding: .utf8)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // Picks up changes made with the command line tool.
    private func loadSettings() {
        guard let text = try? String(contentsOfFile: settingsPath, encoding: .utf8), !text.isEmpty else { return }
        let saved = Settings(text: text)
        guard saved != settings else { return }
        loading = true
        settings = saved
        loading = false
    }

    // Written in place: the folder belongs to root, only the files are ours.
    private func save() {
        do {
            try settings.text.write(toFile: settingsPath, atomically: false, encoding: .utf8)
            message = nil
        } catch {
            message = "Couldn't save settings. Install Dexamfetamine again."
        }
    }

    var summary: String {
        guard let status else { return "Background service isn't running" }
        switch status.reason {
        case "ac": return "Staying awake: plugged in"
        case "open": return "Staying awake: lid open"
        case "in_use": return "Awake while the screen is on"
        case "closed": return "Staying awake: lid closed"
        case "low": return "Can sleep: battery is low"
        case "off": return "Off: normal sleep"
        default: return "Can sleep"
        }
    }

    var icon: String {
        guard let status else { return "exclamationmark.triangle" }
        return status.awake ? "pills.fill" : "pills"
    }

    func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            message = nil
        } catch {
            message = "Couldn't change the login setting: \(error.localizedDescription)"
        }
        refresh()
    }

    func webhookAlert() -> NSAlert {
        let alert = NSAlert()
        alert.messageText = hasWebhook ? "Change where Slack messages go" : "Set up Slack messages"
        alert.informativeText = """
            1. Click Open Slack. Pick your workspace, then Next and Create.
            2. In the sidebar, open Incoming Webhooks and switch it on.
            3. Click Add New Webhook and choose where messages should go.
            4. Copy the webhook URL, come back here and click Paste and Save.

            Some workspaces need an admin to approve the app first.
            """
        alert.addButton(withTitle: "Open Slack")
        alert.addButton(withTitle: "Paste and Save")
        alert.addButton(withTitle: "Cancel")
        return alert
    }

    func editWebhook() {
        let alert = webhookAlert()
        while true {
            NSApp.activate(ignoringOtherApps: true)
            switch alert.runModal() {
            case .alertFirstButtonReturn:
                NSWorkspace.shared.open(slackAppLink)  // The steps stay on screen.
            case .alertSecondButtonReturn:
                if saveWebhook(NSPasteboard.general.string(forType: .string) ?? "") { return }
                alert.informativeText = """
                    The clipboard doesn't have a Slack webhook URL. It should start with \
                    https://hooks.slack.com/. Copy it from the Incoming Webhooks page and try again.
                    """
            default:
                return
            }
        }
    }

    /// Returns false if the text isn't a webhook URL.
    private func saveWebhook(_ text: String) -> Bool {
        let url = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard url.range(of: #"^https://hooks\.slack\.com/[A-Za-z0-9/_-]+$"#, options: .regularExpression) != nil
        else { return false }
        do {
            try url.write(toFile: webhookPath, atomically: false, encoding: .utf8)
            refresh()
            sendTest()
        } catch {
            message = "Couldn't save the webhook. Install Dexamfetamine again."
        }
        return true
    }

    func sendTest() {
        guard let url = URL(string: webhook) else { return }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(#"{"text":"Test from Dexamfetamine: battery messages will arrive here."}"#.utf8)
        message = "Sending…"
        Task {
            let response = try? await URLSession.shared.data(for: request).1 as? HTTPURLResponse
            message = response?.statusCode == 200 ? "Test message sent. Check Slack." : "Slack didn't accept the message."
        }
    }
}
