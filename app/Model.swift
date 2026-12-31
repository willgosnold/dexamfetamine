import AppKit
import ServiceManagement
import SwiftUI

let supportDir = "/Library/Application Support/dexamfetamine"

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
    @Published var settings: Settings { didSet { if settings != oldValue { save() } } }
    @Published var status: Status?
    @Published var hasWebhook = false
    @Published var opensAtLogin = false
    @Published var message: String?

    private let settingsPath = supportDir + "/settings.conf"
    private let webhookPath = supportDir + "/slack-webhook"
    private let statusPath = supportDir + "/status"
    private var timer: Timer?

    init() {
        settings = Settings(text: (try? String(contentsOfFile: settingsPath, encoding: .utf8)) ?? "")
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func refresh() {
        let text = (try? String(contentsOfFile: statusPath, encoding: .utf8)) ?? ""
        status = Status(text: text, now: Int(Date().timeIntervalSince1970))
        hasWebhook = !webhook.isEmpty
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }

    private var webhook: String {
        ((try? String(contentsOfFile: webhookPath, encoding: .utf8)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // Written in place: the folder belongs to root, only the files are ours.
    private func save() {
        do {
            try settings.text.write(toFile: settingsPath, atomically: false, encoding: .utf8)
            message = nil
        } catch {
            message = "Couldn't save settings. Run install.sh again."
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

    func editWebhook() {
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        field.placeholderString = "https://hooks.slack.com/services/..."
        let alert = NSAlert()
        alert.messageText = "Slack webhook"
        alert.informativeText = hasWebhook
            ? "One is already saved. Paste a new URL to replace it."
            : "Paste the webhook URL for the channel or person to message."
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let url = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard url.range(of: #"^https://hooks\.slack\.com/[A-Za-z0-9/_-]+$"#, options: .regularExpression) != nil
        else {
            message = "That isn't a Slack webhook URL, so nothing changed."
            return
        }
        do {
            try url.write(toFile: webhookPath, atomically: false, encoding: .utf8)
            message = "Slack webhook saved."
        } catch {
            message = "Couldn't save the webhook. Run install.sh again."
        }
        refresh()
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
            message = response?.statusCode == 200 ? "Test message sent." : "Slack didn't accept the message."
        }
    }
}
