import SwiftUI

struct XboxCloudView: View {
    @EnvironmentObject private var engine: EngineController
    @EnvironmentObject private var xbox: XboxLiveAuth
    @EnvironmentObject private var store: EditorStore
    @Binding var selection: Int

    @State private var exporting = false
    @State private var confirmUpload = false
    @State private var confirmRestore = false

    var body: some View {
        NavigationStack {
            ZStack {
                LeonidaBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        accountCard

                        WindowsRelayCard()

                        if store.isBusy {
                            busyCard
                        }

                        if let status = store.statusBanner, !status.isEmpty {
                            GlassPanel(padding: 14) {
                                HStack(spacing: 10) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(LeonidaPalette.cash)
                                    Text(status)
                                        .font(.subheadline)
                                        .foregroundStyle(LeonidaPalette.shell)
                                }
                            }
                        }

                        if let err = store.errorBanner ?? xbox.errorMessage, !err.isEmpty {
                            GlassPanel(padding: 14) {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(LeonidaPalette.coral)
                                    Text(err)
                                        .font(.subheadline)
                                        .foregroundStyle(LeonidaPalette.coral)
                                }
                            }
                        }

                        if xbox.signedIn {
                            downloadAndUploadControls
                        }

                        if store.xboxNeedsTitleChoice && !store.xboxGames.isEmpty {
                            titlePickerCard
                        }

                        if !store.xboxSaves.isEmpty {
                            downloadedSavesList
                        }

                        Button { exporting = true } label: {
                            Label("Share exported saves", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(GlassButtonStyle())
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Xbox Cloud")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .task {
                await xbox.restore(engine: engine)
                await store.refreshState(engine: engine)
            }
            .onReceive(NotificationCenter.default.publisher(for: .saveGarageXboxSignIn)) { _ in
                Task {
                    await xbox.signIn(engine: engine)
                    await store.refreshState(engine: engine)
                }
            }
            .sheet(isPresented: $exporting) {
                SaveLibraryView(selection: $selection)
            }
            .alert("Send to Xbox Cloud?", isPresented: $confirmUpload) {
                Button("Cancel", role: .cancel) {}
                Button("Send to Xbox") {
                    Task { await store.xboxSendToCloud(engine: engine) }
                }
            } message: {
                Text("This encodes your edited GTA VI saves and uploads them to Xbox Connected Storage. A local backup stays on your iPhone.")
            }
            .alert("Restore Backup to Xbox?", isPresented: $confirmRestore) {
                Button("Cancel", role: .cancel) {}
                Button("Restore Backup", role: .destructive) {
                    Task { await store.xboxRestoreBackup(engine: engine) }
                }
            } message: {
                Text("This uploads your pre-edit backup save back to Xbox Cloud.")
            }
        }
    }

    private var accountCard: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Xbox Live Account", systemImage: "person.crop.circle.fill")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.shell)
                    Spacer()
                    Text(xbox.signedIn ? (store.xboxConnected ? "Connected" : "Signed in") : "Not signed in")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(xbox.signedIn ? LeonidaPalette.cash : LeonidaPalette.smoke)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(LeonidaPalette.night800.opacity(0.8), in: Capsule())
                }

                if !store.xboxGamertag.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.xboxGamertag)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(LeonidaPalette.lagoon)
                        if !store.xboxXuid.isEmpty {
                            Text("XUID: \(store.xboxXuid)")
                                .font(.caption.monospaced())
                                .foregroundStyle(LeonidaPalette.smoke)
                        }
                    }
                } else {
                    Text(xbox.signedIn
                         ? "Microsoft token stored in iPhone Keychain. Tap Download below to link Xbox Live and pull your GTA VI saves."
                         : "Sign in with Microsoft directly on this iPhone. Your tokens stay in Keychain and requests are signed locally with ECDSA P-256.")
                        .font(.subheadline)
                        .foregroundStyle(LeonidaPalette.haze)
                }

                if xbox.signedIn {
                    HStack(spacing: 12) {
                        Button {
                            Task {
                                await xbox.signIn(engine: engine)
                                await store.refreshState(engine: engine)
                            }
                        } label: {
                            Label("Reconnect", systemImage: "arrow.triangle.2.circlepath")
                        }
                        .buttonStyle(GlassButtonStyle())
                        .disabled(store.isBusy)

                        Button {
                            Task {
                                await xbox.signOut(engine: engine)
                                await store.refreshState(engine: engine)
                            }
                        } label: {
                            Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                        .buttonStyle(GlassButtonStyle())
                        .disabled(store.isBusy)
                    }
                } else {
                    Button {
                        Task {
                            await xbox.signIn(engine: engine)
                            await store.refreshState(engine: engine)
                        }
                    } label: {
                        Label("Sign in with Microsoft", systemImage: "person.badge.key.fill")
                    }
                    .buttonStyle(GlassButtonStyle(prominent: true))
                    .disabled(engine.phase != .ready || store.isBusy)
                }
            }
        }
    }

    private var busyCard: some View {
        GlassPanel(padding: 16) {
            HStack(spacing: 12) {
                ProgressView()
                    .tint(LeonidaPalette.magenta)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.busyMessage.isEmpty ? "Working..." : store.busyMessage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LeonidaPalette.shell)
                    Text("Running directly on your iPhone")
                        .font(.caption)
                        .foregroundStyle(LeonidaPalette.smoke)
                }
                Spacer()
            }
        }
    }

    private var downloadAndUploadControls: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                Label("Cloud Save Sync", systemImage: "arrow.up.arrow.down.circle.fill")
                    .font(.headline)
                    .foregroundStyle(LeonidaPalette.shell)

                Button {
                    Task { await store.xboxConnectAndDownload(engine: engine) }
                } label: {
                    Label(
                        store.xboxSaves.isEmpty ? "Download saves from Xbox Cloud" : "Refresh saves from Xbox Cloud",
                        systemImage: "icloud.and.arrow.down.fill"
                    )
                }
                .buttonStyle(GlassButtonStyle(prominent: true))
                .disabled(engine.phase != .ready || store.isBusy)

                if !store.xboxSaves.isEmpty {
                    Button {
                        confirmUpload = true
                    } label: {
                        HStack {
                            Image(systemName: "icloud.and.arrow.up.fill")
                            Text(store.xboxPendingCount > 0
                                 ? "Send to Xbox (\(store.xboxPendingCount) edited)"
                                 : "Send to Xbox")
                        }
                    }
                    .buttonStyle(GlassButtonStyle(prominent: store.xboxPendingCount > 0 || !store.drafts.isEmpty))
                    .disabled(engine.phase != .ready || store.isBusy)
                }

                if store.xboxCanRestore {
                    Button {
                        confirmRestore = true
                    } label: {
                        Label("Restore pre-edit backup to Xbox", systemImage: "clock.arrow.circlepath")
                    }
                    .buttonStyle(GlassButtonStyle())
                    .disabled(engine.phase != .ready || store.isBusy)
                }
            }
        }
    }

    private var titlePickerCard: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 10) {
                Label("Confirm Game Title", systemImage: "gamecontroller.fill")
                    .font(.headline)
                    .foregroundStyle(LeonidaPalette.gold)
                ForEach(Array(store.xboxGames.enumerated()), id: \.offset) { _, game in
                    Button {
                        Task { await store.xboxConfirmTitle(game.str("id"), engine: engine) }
                    } label: {
                        HStack {
                            Text(game.str("name", default: game.str("id")))
                                .foregroundStyle(LeonidaPalette.shell)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(LeonidaPalette.magenta)
                        }
                        .padding(12)
                        .background(LeonidaPalette.night800.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
    }

    private var downloadedSavesList: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Downloaded GTA VI Saves", systemImage: "externaldrive.badge.checkmark")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.lagoon)
                    Spacer()
                    Text("\(store.xboxSaves.count) slots")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(LeonidaPalette.smoke)
                }

                Text("Tap any save slot to decrypt and open it directly in the native Liquid Glass Editor.")
                    .font(.caption)
                    .foregroundStyle(LeonidaPalette.haze)

                ForEach(Array(store.xboxSaves.enumerated()), id: \.offset) { _, save in
                    Button {
                        Task {
                            let ok = await store.xboxOpenSaveInEditor(slotName: save.str("slot"), engine: engine)
                            if ok { selection = 2 }
                        }
                    } label: {
                        HStack(alignment: .center, spacing: 12) {
                            Image(systemName: "doc.fill")
                                .font(.title3)
                                .foregroundStyle(LeonidaPalette.magenta)
                                .frame(width: 34, height: 34)
                                .background(LeonidaPalette.night800, in: RoundedRectangle(cornerRadius: 10))

                            VStack(alignment: .leading, spacing: 4) {
                                Text(save.str("title", default: "Story Save"))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(LeonidaPalette.shell)
                                    .multilineTextAlignment(.leading)
                                HStack(spacing: 8) {
                                    Text(save.str("slot"))
                                        .font(.caption.monospaced())
                                        .foregroundStyle(LeonidaPalette.flamingo)
                                    if !save.str("percent").isEmpty {
                                        Text(save.str("percent"))
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(LeonidaPalette.cash)
                                    }
                                    if !save.str("savedAt").isEmpty {
                                        Text(Self.shortDate(save.str("savedAt")))
                                            .font(.caption)
                                            .foregroundStyle(LeonidaPalette.smoke)
                                    }
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(LeonidaPalette.smoke)
                        }
                        .padding(12)
                        .background(LeonidaPalette.night800.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(store.isBusy)
                }
            }
        }
    }

    private static func shortDate(_ iso: String) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: iso) ?? ISO8601DateFormatter().date(from: iso) {
            let out = DateFormatter()
            out.dateStyle = .short
            out.timeStyle = .short
            return out.string(from: d)
        }
        return String(iso.prefix(16))
    }
}
