import SwiftUI

struct Panel: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dexamfetamine").font(.headline)
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(detail(at: context.date))
                            .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                    }
                }
                Spacer()
                toggle("Dexamfetamine", $model.settings.enabled).controlSize(.regular)
            }
            Divider()
            Group {
                heading("Stay awake")
                row("Plugged in") { toggle("Plugged in", $model.settings.acAwake) }
                row("Unplugged, lid open") { toggle("Unplugged, lid open", $model.settings.openAwake) }
                row("Unplugged, lid closed") {
                    NumberField(label: "Minutes", unit: "min", value: $model.settings.lidMinutes,
                                range: Settings.minuteRange, step: 1)
                        .disabled(!model.settings.lidAwake)
                    toggle("Unplugged, lid closed", $model.settings.lidAwake)
                }
                Divider()
                heading("On battery")
                row("Message me on Slack at") {
                    NumberField(label: "Message level", unit: "%", value: $model.settings.warnPct,
                                range: Settings.percentRange, step: 5)
                        .disabled(!model.settings.warn)
                    toggle("Message me on Slack", $model.settings.warn)
                }
                row("Allow sleep below") {
                    NumberField(label: "Sleep level", unit: "%", value: $model.settings.sleepPct,
                                range: Settings.percentRange, step: 5)
                        .disabled(!model.settings.lowSleep)
                    toggle("Allow sleep on low battery", $model.settings.lowSleep)
                }
                if alertMayBeLate {
                    Text("Your Mac may be asleep before it reaches the Slack level.")
                        .font(.caption).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .disabled(!model.settings.enabled)
            Divider()
            row("Slack") {
                if model.hasWebhook { Button("Send test") { model.sendTest() } }
                Button(model.hasWebhook ? "Change…" : "Set up…") { model.editWebhook() }
            }
            row("Open at login") {
                toggle("Open at login", Binding(get: { model.opensAtLogin }, set: model.setOpensAtLogin))
            }
            if let message = model.message {
                Text(message).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Button("Reset to defaults") { model.settings = Settings() }
                Spacer()
                Button("Quit menu") { NSApp.terminate(nil) }
                    .help("Hides this menu. Your rules keep running in the background.")
            }
        }
        .controlSize(.small)
        .padding(14)
        .frame(width: 320)
    }

    private func detail(at date: Date) -> String {
        var text = model.summary
        guard let status = model.status else { return text }
        if status.reason == "closed" {
            let left = max(0, status.closedSince + model.settings.lidMinutes * 60 - Int(date.timeIntervalSince1970))
            text += String(format: ", %d:%02d left", left / 60, left % 60)
        }
        return text + " · \(status.battery)%"
    }

    private var alertMayBeLate: Bool {
        let s = model.settings
        return s.enabled && s.warn && s.lowSleep && s.warnPct < s.sleepPct
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
    }

    private func toggle(_ label: String, _ value: Binding<Bool>) -> some View {
        Toggle(label, isOn: value).toggleStyle(.switch).labelsHidden()
    }

    private func row<Controls: View>(_ label: String, @ViewBuilder controls: () -> Controls) -> some View {
        HStack(spacing: 8) {
            Text(label)
            Spacer()
            controls()
        }
    }
}

struct NumberField: View {
    let label: String
    let unit: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    private var clamped: Binding<Int> {
        Binding(get: { value }, set: { value = min(max($0, range.lowerBound), range.upperBound) })
    }

    var body: some View {
        HStack(spacing: 4) {
            TextField(label, value: clamped, format: .number.grouping(.never))
                .textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing)
                .labelsHidden().frame(width: 44)
            Text(unit).foregroundStyle(.secondary)
            Stepper(label, value: clamped, in: range, step: step).labelsHidden()
        }
    }
}
