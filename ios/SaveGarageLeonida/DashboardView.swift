import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var library: SaveLibrary

    var body: some View {
        NavigationStack {
            ZStack {
                LeonidaBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("LEONIDA • XBOX CLOUD")
                                .font(.caption.weight(.bold))
                                .tracking(2.4)
                                .foregroundStyle(LeonidaPalette.peach)
                            Text("Your garage.\nYour story.")
                                .font(.system(size: 38, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                            Text("A little Leonida sunshine for your GTA VI saves.")
                                .foregroundStyle(.white.opacity(0.72))
                        }
                        .padding(.top, 20)

                        GlassPanel {
                            HStack {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("LOCAL SAVE FILES")
                                        .font(.caption.weight(.bold))
                                        .tracking(1.5)
                                        .foregroundStyle(LeonidaPalette.peach)
                                    Text("\(library.files.count)")
                                        .font(.system(size: 42, weight: .bold, design: .rounded))
                                    Text("files stored on this iPhone")
                                        .foregroundStyle(.white.opacity(0.68))
                                }
                                Spacer()
                                Image(systemName: "externaldrive.badge.checkmark")
                                    .font(.system(size: 42))
                                    .foregroundStyle(LeonidaPalette.hotPink)
                            }
                        }

                        GlassPanel {
                            VStack(alignment: .leading, spacing: 12) {
                                Label("XBOX CLOUD SAVES", systemImage: "cloud.fill")
                                    .font(.caption.weight(.bold))
                                    .tracking(1)
                                    .foregroundStyle(LeonidaPalette.peach)
                                HStack(spacing: 8) {
                                    Circle().fill(LeonidaPalette.sunset).frame(width: 8, height: 8)
                                    Text("Direct iPhone connection is not available yet")
                                        .font(.subheadline.weight(.semibold))
                                }
                                .foregroundStyle(.white)
                                Text("The original Xbox connector relies on the Xbox app's Windows sign-in broker. This iPhone build does not have an equivalent supported connector.")
                                    .font(.footnote)
                                    .foregroundStyle(.white.opacity(0.68))
                            }
                        }

                        HStack(spacing: 12) {
                            Label("Xbox Series X|S", systemImage: "gamecontroller.fill")
                            Spacer()
                            Label("iPhone files", systemImage: "iphone")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.72))
                    }
                    .padding(20)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}
