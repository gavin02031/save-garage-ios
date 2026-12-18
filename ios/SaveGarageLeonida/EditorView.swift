import SwiftUI

struct XboxCloudView: View {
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
                                .foregroundStyle(LeonidaPalette.peach)
                            Text("Cloud saves")
                                .font(.system(size: 34, weight: .black, design: .rounded))
                            Text("Your Xbox story saves, organized in one place.")
                                .foregroundStyle(.white.opacity(0.72))
                        }
                        .padding(.top, 18)

                        GlassPanel {
                            HStack(spacing: 12) {
                                Image(systemName: "xbox.logo")
                                    .font(.system(size: 34, weight: .medium))
                                    .foregroundStyle(LeonidaPalette.hotPink)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Xbox account connection")
                                        .font(.headline)
                                    Text("Not connected")
                                        .font(.subheadline)
                                        .foregroundStyle(LeonidaPalette.peach)
                                }
                                Spacer()
                                Image(systemName: "lock.fill")
                                    .foregroundStyle(.white.opacity(0.55))
                            }
                        }

                        GlassPanel {
                            VStack(alignment: .leading, spacing: 10) {
                                Label("Why connection is unavailable", systemImage: "info.circle.fill")
                                    .font(.headline)
                                    .foregroundStyle(LeonidaPalette.peach)
                                Text("The current Save Garage Xbox cloud connector signs each request through Microsoft.GamePlatform.Services inside the Windows Xbox app. It launches a Windows PowerShell broker and is explicitly Windows-only.")
                                    .foregroundStyle(.white.opacity(0.82))
                                Text("Microsoft documents XUserGetTokenAndSignatureUtf16Async for Windows, Steam Deck, Xbox One, and Xbox Series. iOS is not a supported platform. The API returns both the XSTS token and the per-request signature; the existing Windows Xbox-app broker supplies them, but this iPhone app cannot call that API.")
                                    .font(.footnote)
                                    .foregroundStyle(.white.opacity(0.66))
                            }
                        }

                        GlassPanel {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("What is ready on iPhone", systemImage: "checkmark.circle.fill")
                                    .font(.headline)
                                    .foregroundStyle(LeonidaPalette.aqua)
                                Text("The native Leonida interface and local file library can import, keep, share and delete files. They cannot fetch or write your Xbox cloud saves until Microsoft authentication and signing can be done through a supported iOS route.")
                                    .foregroundStyle(.white.opacity(0.82))
                            }
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Xbox Cloud")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
