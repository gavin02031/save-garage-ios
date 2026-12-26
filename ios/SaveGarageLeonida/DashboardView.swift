import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var library: SaveLibrary
    @EnvironmentObject private var engine: EngineController
    @EnvironmentObject private var xbox: XboxLiveAuth
    @EnvironmentObject private var store: EditorStore
    @Binding var selection: Int

    var body: some View {
        NavigationStack {
            ZStack {
                LeonidaBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        heroCard
                        xboxQuickCard
                        quickActionsCard
                        engineStatusCard
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
            }
            .navigationTitle("Save Garage")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        }
    }

    private var heroCard: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("LEONIDA · 1.69.1")
                        .font(.caption.weight(.bold))
                        .tracking(1.4)
                        .foregroundStyle(LeonidaPalette.flamingo)
                    Spacer()
                    statusBadge
                }
                Text("GTA VI Save Editor")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(LeonidaPalette.shell)
                Text("Native Liquid Glass editor powered by the full Save Garage 1.69.1 engine on your iPhone — no PC required.")
                    .font(.subheadline)
                    .foregroundStyle(LeonidaPalette.haze)
            }
        }
    }

    private var xboxQuickCard: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Xbox Cloud · On Device", systemImage: "cloud.fill")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.lagoon)
                    Spacer()
                    if !store.xboxGamertag.isEmpty {
                        Text(store.xboxGamertag)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(LeonidaPalette.cash)
                    }
                }
                Text("Sign in with Microsoft, download your GTA VI cloud saves, edit every tab natively, and Send to Xbox straight from your phone.")
                    .font(.subheadline)
                    .foregroundStyle(LeonidaPalette.haze)
                HStack(spacing: 12) {
                    Button {
                        selection = 3
                    } label: {
                        Label(xbox.signedIn ? "Open Xbox Cloud" : "Connect Xbox", systemImage: "cloud.fill")
                    }
                    .buttonStyle(GlassButtonStyle(prominent: true))

                    if store.activeSlot != nil {
                        Button {
                            selection = 2
                        } label: {
                            Label("Resume Editor", systemImage: "slider.horizontal.3")
                        }
                        .buttonStyle(GlassButtonStyle())
                    }
                }
            }
        }
    }

    private var quickActionsCard: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                Text("Quick Launch")
                    .font(.headline)
                    .foregroundStyle(LeonidaPalette.shell)
                HStack(spacing: 12) {
                    Button {
                        selection = 1
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "externaldrive.fill")
                                .font(.title3)
                                .foregroundStyle(LeonidaPalette.tangerine)
                            Text("Saves (\(library.files.count))")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    .buttonStyle(GlassButtonStyle())

                    Button {
                        selection = 2
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.title3)
                                .foregroundStyle(LeonidaPalette.magenta)
                            Text("Native Editor")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    .buttonStyle(GlassButtonStyle())
                }
            }
        }
    }

    private var engineStatusCard: some View {
        GlassPanel {
            HStack {
                Label("Local Python Engine", systemImage: "cpu.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LeonidaPalette.shell)
                Spacer()
                switch engine.phase {
                case .ready:
                    Text("Ready · v\(engine.version.isEmpty ? "1.69.1" : engine.version)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(LeonidaPalette.cash)
                case .starting, .idle:
                    HStack(spacing: 6) {
                        ProgressView().tint(LeonidaPalette.tangerine)
                        Text("Starting...")
                            .font(.caption)
                            .foregroundStyle(LeonidaPalette.haze)
                    }
                case .failed(let msg):
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(LeonidaPalette.coral)
                        .lineLimit(2)
                }
            }
        }
    }

    private var statusBadge: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(engine.phase == .ready ? LeonidaPalette.cash : LeonidaPalette.tangerine)
                .frame(width: 8, height: 8)
            Text(engine.phase == .ready ? "ONLINE" : "BOOTING")
                .font(.caption2.weight(.bold))
                .foregroundStyle(LeonidaPalette.shell)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(LeonidaPalette.night800.opacity(0.8), in: Capsule())
    }
}
