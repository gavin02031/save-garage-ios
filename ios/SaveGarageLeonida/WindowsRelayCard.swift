import SwiftUI

/// "Windows Upload Relay" card on the Xbox Cloud tab.
/// Xbox Cloud lets this iPhone download GTA VI saves, but only the Windows Xbox app's sign-in may write them.
/// The relay (windows-relay/Start-SaveGarage-Relay.bat) runs on the PC and forwards uploads from this phone.
struct WindowsRelayCard: View {
    @EnvironmentObject private var engine: EngineController

    @State private var enabled = false
    @State private var host = ""
    @State private var port = "8787"
    @State private var pin = ""
    @State private var loaded = false
    @State private var testing = false
    @State private var statusText: String?
    @State private var statusOK: Bool?
    @State private var savedConfigured = false
    @State private var connectedName = ""

    private let api = SaveGarageAPIClient()

    var body: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Windows Upload Relay", systemImage: "desktopcomputer")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.shell)
                    Spacer()
                    statusPill
                }

                Text("Only needed to upload edits back to Xbox Cloud. Downloading and editing stay 100% on this iPhone.")
                    .font(.caption)
                    .foregroundStyle(LeonidaPalette.haze)

                Toggle(isOn: $enabled) {
                    Text("Use relay for Send to Xbox")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LeonidaPalette.shell)
                }
                .tint(LeonidaPalette.magenta)

                HStack(spacing: 10) {
                    field("PC IP address", text: $host, placeholder: "192.168.1.42")
                        .keyboardType(.numbersAndPunctuation)
                    field("Port", text: $port, placeholder: "8787")
                        .keyboardType(.numberPad)
                        .frame(width: 90)
                }

                field("6-digit PIN", text: $pin, placeholder: "123456")
                    .keyboardType(.numberPad)

                HStack(spacing: 12) {
                    Button {
                        Task { await testAndSave() }
                    } label: {
                        Label(testing ? "Testing…" : "Test & Save", systemImage: "antenna.radiowaves.left.and.right")
                    }
                    .buttonStyle(GlassButtonStyle(prominent: true))
                    .disabled(testing || engine.phase != .ready)

                    if savedConfigured {
                        Button {
                            Task { await clearRelay() }
                        } label: {
                            Label("Forget", systemImage: "xmark.circle")
                        }
                        .buttonStyle(GlassButtonStyle())
                        .disabled(testing)
                    }
                }

                if let statusText {
                    Text(statusText)
                        .font(.caption)
                        .foregroundStyle(statusOK == true ? LeonidaPalette.cash : (statusOK == false ? LeonidaPalette.coral : LeonidaPalette.tangerine))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("On the PC: double-click Start-SaveGarage-Relay.bat, allow it on Private networks, and type the IP and PIN it shows here.")
                    .font(.caption2)
                    .foregroundStyle(LeonidaPalette.smoke)
            }
        }
        .task {
            if !loaded { await loadRelay() }
        }
        .onChange(of: engine.phase) { _, phase in
            if phase == .ready && !loaded {
                Task { await loadRelay() }
            }
        }
    }

    private var statusPill: some View {
        let text: String
        let color: Color
        if statusOK == true {
            text = connectedName.isEmpty ? "Connected" : "Connected • \(connectedName)"
            color = LeonidaPalette.cash
        } else if statusOK == false {
            text = "Not connected"
            color = LeonidaPalette.coral
        } else if savedConfigured && enabled {
            text = "Saved"
            color = LeonidaPalette.lagoon
        } else if savedConfigured {
            text = "Off"
            color = LeonidaPalette.smoke
        } else {
            text = "Not set up"
            color = LeonidaPalette.smoke
        }
        return Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(LeonidaPalette.night800.opacity(0.8), in: Capsule())
    }

    private func field(_ title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(LeonidaPalette.smoke)
            TextField(placeholder, text: text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.body.monospaced())
                .foregroundStyle(LeonidaPalette.shell)
                .padding(10)
                .background(LeonidaPalette.night800.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func apply(_ res: [String: Any]) {
        host = res.str("host")
        let p = (res["port"] as? Int) ?? Int(res.str("port")) ?? 8787
        port = String(p)
        pin = res.str("pin")
        enabled = (res["enabled"] as? Bool) ?? false
        savedConfigured = (res["configured"] as? Bool) ?? false
    }

    private func loadRelay() async {
        guard engine.phase == .ready else { return }
        do {
            let res = try await api.postJSON(engine: engine, path: "/api/xbox-cloud/relay", body: ["op": "get"])
            apply(res)
            loaded = true
        } catch {
            statusText = error.localizedDescription
            statusOK = false
        }
    }

    private func testAndSave() async {
        testing = true
        defer { testing = false }
        statusText = nil
        statusOK = nil
        let portNumber = Int(port.trimmingCharacters(in: .whitespaces)) ?? 8787
        let cleanHost = host.trimmingCharacters(in: .whitespaces)
        let cleanPin = pin.trimmingCharacters(in: .whitespaces)
        do {
            let saved = try await api.postJSON(engine: engine, path: "/api/xbox-cloud/relay", body: [
                "op": "save",
                "host": cleanHost,
                "port": portNumber,
                "pin": cleanPin,
                "enabled": enabled,
            ])
            apply(saved)
            let res = try await api.postJSON(engine: engine, path: "/api/xbox-cloud/relay", body: ["op": "test"])
            let ok = (res["ok"] as? Bool) ?? false
            let hostname = res.str("hostname")
            let latency = (res["latencyMs"] as? Int) ?? 0
            statusOK = ok
            connectedName = hostname
            if ok {
                var text = hostname.isEmpty ? "Connected" : "Connected • \(hostname)"
                if latency > 0 { text += " • \(latency) ms" }
                if !enabled { text += ". Relay is saved but turned off." }
                if (res["xboxAppReady"] as? Bool) == false {
                    text += " The Xbox app is not installed on that PC."
                    statusOK = false
                }
                statusText = text
            } else {
                statusText = res.str("message", default: "Windows Relay rejected the PIN.")
            }
        } catch {
            statusOK = false
            statusText = error.localizedDescription
        }
    }

    private func clearRelay() async {
        do {
            let res = try await api.postJSON(engine: engine, path: "/api/xbox-cloud/relay", body: ["op": "clear"])
            apply(res)
            enabled = false
            statusText = "Relay settings removed."
            statusOK = nil
        } catch {
            statusOK = false
            statusText = error.localizedDescription
        }
    }
}
