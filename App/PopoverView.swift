import ANTSCore
import AppKit
import SwiftUI

struct PopoverView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("ANTS")
                    .font(.headline)
                Text(model.statusLine)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if model.minerMissing {
                    HStack(spacing: 8) {
                        Text("brew install xmrig")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Button("Copy") { copyInstallCommand() }
                            .buttonStyle(.borderless)
                            .controlSize(.small)
                    }
                }
            }

            sliderRow(title: "CPU", value: "\(model.cpuDraft)%") {
                Slider(
                    value: Binding(
                        get: { Double(model.cpuDraft) },
                        set: { model.cpuDraft = Int($0.rounded()) }
                    ),
                    in: Double(ANTSDefaults.cpuMin)...Double(ANTSDefaults.cpuMax),
                    step: Double(ANTSDefaults.cpuStep),
                    onEditingChanged: { editing in
                        if !editing { model.commitCPU() }
                    }
                )
                .accessibilityLabel("Processor use")
            }

            VStack(alignment: .leading, spacing: 4) {
                sliderRow(title: "Battery", value: "\(model.settings.batteryFloor)%") {
                    Slider(
                        value: Binding(
                            get: { Double(model.settings.batteryFloor) },
                            set: { model.setBatteryFloor(Int($0.rounded())) }
                        ),
                        in: Double(ANTSDefaults.batteryMin)...Double(ANTSDefaults.batteryMax),
                        step: 1,
                        onEditingChanged: { editing in
                            if !editing { model.commitBattery() }
                        }
                    )
                    .disabled(!model.hasBattery)
                    .accessibilityLabel("Battery stop")
                }
                Text(model.hasBattery
                    ? "On battery, mining stops here. Plugged in, it keeps going."
                    : "This Mac has no battery, so this waits for a laptop.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 10) {
                toggleRow(
                    title: "Only when I'm away",
                    caption: "After 2 quiet minutes. Stops when you come back.",
                    isOn: Binding(
                        get: { model.settings.onlyWhenAway },
                        set: { model.setAway($0) }
                    )
                )
                toggleRow(
                    title: "Start automatically",
                    caption: model.loginNote ?? "Turns on now, and opens when you log in.",
                    isOn: Binding(
                        get: { model.settings.startAutomatically },
                        set: { model.setStartAutomatically($0) }
                    )
                )
            }

            VStack(alignment: .leading, spacing: 8) {
                addressField
                field(title: "Pool", text: $model.poolDraft, prompt: ANTSDefaults.pool)
            }

            Button(action: { model.pressButton() }) {
                Text(model.settings.armed ? "Stop" : "ANTS")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            if let saveError = model.saveError {
                Text(saveError)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button("Quit") {
                model.shutdown()
                NSApp.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
        }
        .padding(16)
        .frame(width: 300)
        .fixedSize(horizontal: true, vertical: true)
    }

    private func sliderRow<Control: View>(title: String, value: String, @ViewBuilder control: () -> Control) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(value)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            control()
        }
    }

    private func toggleRow(title: String, caption: String, isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(title, isOn: isOn)
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.leading, 20)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var addressField: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Address")
                    .font(.subheadline)
                Spacer(minLength: 8)
                Button("Paste", action: pasteAddress)
                    .buttonStyle(.borderless)
                    .controlSize(.small)
            }
            TextField("", text: $model.addressDraft, prompt: Text("4… or 8…"))
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
                .onSubmit {
                    model.commitDrafts()
                    model.tick()
                }
        }
    }

    private func field(title: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
            TextField("", text: text, prompt: Text(prompt))
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12, design: .monospaced))
                .onSubmit {
                    model.commitDrafts()
                    model.tick()
                }
        }
    }

    private func pasteAddress() {
        guard let raw = NSPasteboard.general.string(forType: .string) else { return }
        let address = normalizeAddress(raw)
        guard !address.isEmpty else { return }
        model.addressDraft = address
        model.commitDrafts()
        model.tick()
    }

    private func copyInstallCommand() {
        let command = "brew install xmrig"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
    }
}
