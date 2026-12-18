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
                            Text("LEONIDA • STORY MODE")
                                .font(.caption.weight(.bold))
                                .tracking(2.4)
                                .foregroundStyle(LeonidaPalette.peach)
                            Text("Your garage.\nYour story.")
                                .font(.system(size: 38, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                            Text("Take your saves wherever the road goes.")
                                .foregroundStyle(.white.opacity(0.72))
                        }
                        .padding(.top, 20)

                        GlassPanel {
                            HStack {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("YOUR SAVE LIBRARY")
                                        .font(.caption.weight(.bold))
                                        .tracking(1.5)
                                        .foregroundStyle(LeonidaPalette.peach)
                                    Text("\(library.files.count)")
                                        .font(.system(size: 42, weight: .bold, design: .rounded))
                                    Text("saved files on this iPhone")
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
                                Label("PICK UP WHERE YOU LEFT OFF", systemImage: "sparkles")
                                    .font(.caption.weight(.bold))
                                    .tracking(1)
                                    .foregroundStyle(LeonidaPalette.peach)
                                Text("Bring a save into your library, then open the editor to make changes.")
                                    .foregroundStyle(.white.opacity(0.8))
                                Text("Always keep an untouched backup before editing or transferring a save.")
                                    .font(.footnote)
                                    .foregroundStyle(.white.opacity(0.58))
                            }
                        }

                        HStack(spacing: 12) {
                            Label("PS5 saves", systemImage: "gamecontroller.fill")
                            Spacer()
                            Label("Local files", systemImage: "iphone")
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
