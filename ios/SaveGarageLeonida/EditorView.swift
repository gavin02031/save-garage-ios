import SwiftUI

struct XboxCloudView: View {
    @EnvironmentObject private var engine: EngineController
    @State private var exporting = false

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
                            Text("What this iPhone or iPad can do, and the Windows step that still signs Xbox Cloud requests.")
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
                                    Text("Windows companion required")
                                        .font(.subheadline)
                                        .foregroundStyle(LeonidaPalette.flamingo)
                                }
                                Spacer()
                                Image(systemName: "lock.fill")
                                    .foregroundStyle(LeonidaPalette.smoke)
                            }
                        }

                        GlassPanel {
                            VStack(alignment: .leading, spacing: 10) {
                                Label("Works on this device", systemImage: "checkmark.circle.fill")
                                    .font(.headline)
                                    .foregroundStyle(LeonidaPalette.lagoon)
                                Text("Import an Xbox Save Game Data file, a cloud-download folder or a zip. The on-device engine opens it, every editor tab works, backups stay in Application Support, and you can export Save Game Data plus Save Game Header.")
                                    .foregroundStyle(LeonidaPalette.haze)
                            }
                        }

                        GlassPanel {
                            VStack(alignment: .leading, spacing: 10) {
                                Label("Windows boundary", systemImage: "info.circle.fill")
                                    .font(.headline)
                                    .foregroundStyle(LeonidaPalette.flamingo)
                                Text("Xbox Cloud download and upload call titlestorage.xboxlive.com. Save Garage signs each of those requests with Microsoft.GamePlatform.Services inside the Windows Xbox app, through XUserGetTokenAndSignatureUtf16Async. That API is not available on iOS, so this app does not ask for a Microsoft password or present a fake Connect button.")
                                    .foregroundStyle(LeonidaPalette.haze)
                                Text("To put an edited save back on the console: export it here, copy it to a Windows PC, open Save Garage there, and use Send to Xbox. GarlicSaves sign-in still works for decrypt and re-encrypt of containers the engine already understands.")
                                    .font(.footnote)
                                    .foregroundStyle(LeonidaPalette.smoke)
                            }
                        }

                        Button { exporting = true } label: {
                            Label("Share exported saves", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(GlassButtonStyle(prominent: true))
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Xbox Cloud")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .sheet(isPresented: $exporting) {
                SaveLibraryView(selection: .constant(1))
            }
        }
    }
}
