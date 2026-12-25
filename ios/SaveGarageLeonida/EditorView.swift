import SwiftUI

struct XboxCloudView: View {
    @EnvironmentObject private var engine: EngineController
    @EnvironmentObject private var xbox: XboxLiveAuth
    @State private var exporting = false
    @Binding var selection: Int

    var body: some View {
        NavigationStack {
            ZStack {
                LeonidaBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("XBOX • GTA VI")
                                .font(.caption.weight(.bold))
                                .tracking(2)
                                .foregroundStyle(LeonidaPalette.flamingo)
                            Text("Cloud saves")
                                .font(.system(size: 34, weight: .black, design: .rounded))
                                .foregroundStyle(LeonidaPalette.shell)
                            Text("Sign in with Microsoft, download your GTA VI cloud saves, edit them, and send them back from this iPhone or iPad.")
                                .foregroundStyle(LeonidaPalette.haze)
                        }
                        .padding(.top, 12)

                        GlassPanel {
                            HStack(spacing: 12) {
                                Image(systemName: "xbox.logo")
                                    .font(.system(size: 34, weight: .medium))
                                    .foregroundStyle(LeonidaPalette.magenta)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Xbox Cloud connection")
                                        .font(.headline)
                                        .foregroundStyle(LeonidaPalette.shell)
                                    Text(xbox.status)
                                        .font(.subheadline)
                                        .foregroundStyle(xbox.signedIn ? LeonidaPalette.lagoon : LeonidaPalette.flamingo)
                                }
                                Spacer()
                                Image(systemName: xbox.signedIn ? "checkmark.seal.fill" : "person.crop.circle.badge.questionmark")
                                    .foregroundStyle(xbox.signedIn ? LeonidaPalette.cash : LeonidaPalette.smoke)
                            }
                        }

                        if xbox.signedIn {
                            Button {
                                selection = 2
                            } label: {
                                Label("Open Xbox Cloud in the editor", systemImage: "cloud.fill")
                            }
                            .buttonStyle(GlassButtonStyle(prominent: true))

                            Button {
                                Task { await xbox.signOut(engine: engine) }
                            } label: {
                                Label("Sign out / reconnect", systemImage: "rectangle.portrait.and.arrow.right")
                            }
                            .buttonStyle(GlassButtonStyle())
                        } else {
                            Button {
                                Task { await xbox.signIn(engine: engine) }
                            } label: {
                                Label("Sign in with Microsoft", systemImage: "person.badge.key.fill")
                            }
                            .buttonStyle(GlassButtonStyle(prominent: true))
                            .disabled(engine.phase != .ready)
                        }

                        GlassPanel {
                            VStack(alignment: .leading, spacing: 10) {
                                Label("On this device", systemImage: "checkmark.circle.fill")
                                    .font(.headline)
                                    .foregroundStyle(LeonidaPalette.lagoon)
                                Text("Connect Xbox, download saves, edit every tab, and Send to Xbox. Files export is still available if you want a copy.")
                                    .foregroundStyle(LeonidaPalette.haze)
                            }
                        }

                        if let errorMessage = xbox.errorMessage {
                            GlassPanel {
                                Text(errorMessage)
                                    .foregroundStyle(LeonidaPalette.coral)
                            }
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
            .task { await xbox.restore(engine: engine) }
            .onReceive(NotificationCenter.default.publisher(for: .saveGarageXboxSignIn)) { _ in
                Task { await xbox.signIn(engine: engine) }
            }
            .sheet(isPresented: $exporting) {
                SaveLibraryView(selection: .constant(1))
            }
        }
    }
}
