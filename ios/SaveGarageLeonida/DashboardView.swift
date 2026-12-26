import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @EnvironmentObject private var library: SaveLibrary
    @EnvironmentObject private var engine: EngineController
    @EnvironmentObject private var xbox: XboxLiveAuth
    @Binding var selection: Int
    @State private var importing = false
    @State private var importingKeys = false

    var body: some View {
        NavigationStack {
            ZStack {
                LeonidaBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("SAVE GARAGE • XBOX")
                                .font(.caption.weight(.bold))
                                .tracking(2.2)
                                .foregroundStyle(LeonidaPalette.flamingo)
                            Text("Your garage.\nYour story.")
                                .font(.system(size: 38, weight: .black, design: .rounded))
                                .foregroundStyle(LeonidaPalette.shell)
                            Text("Edit GTA VI Xbox story saves on this iPhone or iPad with the same engine as the desktop app.")
                                .foregroundStyle(LeonidaPalette.haze)
                        }
                        .padding(.top, 4)

                        GlassPanel {
                            HStack {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("ENGINE")
                                        .font(.caption.weight(.bold))
                                        .tracking(1.4)
                                        .foregroundStyle(LeonidaPalette.flamingo)
                                    Text(engineTitle)
                                        .font(.title3.weight(.bold))
                                        .foregroundStyle(LeonidaPalette.shell)
                                    Text(engineDetail)
                                        .font(.footnote)
                                        .foregroundStyle(LeonidaPalette.haze)
                                }
                                Spacer()
                                Circle()
                                    .fill(engineReady ? LeonidaPalette.cash : LeonidaPalette.tangerine)
                                    .frame(width: 12, height: 12)
                            }
                        }

                        GlassPanel {
                            HStack {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("SAVES ON THIS DEVICE")
                                        .font(.caption.weight(.bold))
                                        .tracking(1.4)
                                        .foregroundStyle(LeonidaPalette.flamingo)
                                    Text("\(library.files.count)")
                                        .font(.system(size: 42, weight: .bold, design: .rounded))
                                        .foregroundStyle(LeonidaPalette.shell)
                                    Text("Xbox containers, folders and exports")
                                        .foregroundStyle(LeonidaPalette.haze)
                                }
                                Spacer()
                                Image(systemName: "externaldrive.badge.checkmark")
                                    .font(.system(size: 40))
                                    .foregroundStyle(LeonidaPalette.magenta)
                            }
                        }

                        Button { importing = true } label: {
                            Label("Import Xbox save", systemImage: "folder.badge.plus")
                        }
                        .buttonStyle(GlassButtonStyle(prominent: true))

                        Button { selection = 2 } label: {
                            Label("Open editor", systemImage: "slider.horizontal.3")
                        }
                        .buttonStyle(GlassButtonStyle())
                        .disabled(!engineReady)

                        Button { importingKeys = true } label: {
                            Label("Load Xbox key file", systemImage: "key.fill")
                        }
                        .buttonStyle(GlassButtonStyle())
                        .disabled(!engineReady)

                        GlassPanel {
                            VStack(alignment: .leading, spacing: 10) {
                                Label("Xbox Cloud", systemImage: "cloud.fill")
                                    .font(.headline)
                                    .foregroundStyle(LeonidaPalette.flamingo)
                                Text(xbox.signedIn ? xbox.status : "Not signed in")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(xbox.signedIn ? LeonidaPalette.lagoon : LeonidaPalette.flamingo)
                                Text("Sign in with Microsoft, download your GTA VI cloud saves, edit every tab, and Send to Xbox from this iPhone or iPad.")
                                    .font(.footnote)
                                    .foregroundStyle(LeonidaPalette.haze)
                                Button {
                                    selection = 3
                                } label: {
                                    Label(xbox.signedIn ? "Open Xbox Cloud" : "Sign in on Xbox Cloud", systemImage: "cloud.fill")
                                }
                                .buttonStyle(GlassButtonStyle(prominent: true))
                            }
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Garage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data, .item, .folder, .zip], allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { library.importFiles(urls) }
                if case .failure(let error) = result { library.errorMessage = error.localizedDescription }
            }
            .fileImporter(isPresented: $importingKeys, allowedContentTypes: [.data, .item, .json], allowsMultipleSelection: false) { result in
                guard case .success(let urls) = result, let url = urls.first else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    Task {
                        do { _ = try await engine.uploadKeys(data) }
                        catch { library.errorMessage = error.localizedDescription }
                    }
                } catch {
                    library.errorMessage = error.localizedDescription
                }
            }
        }
    }

    private var engineReady: Bool {
        if case .ready = engine.phase { return true }
        return false
    }

    private var engineTitle: String {
        switch engine.phase {
        case .idle, .starting: return "Starting Save Garage"
        case .ready: return engine.version.isEmpty ? "Ready" : "Ready • \(engine.version)"
        case .failed: return "Engine could not start"
        }
    }

    private var engineDetail: String {
        switch engine.phase {
        case .idle, .starting: return "The on-device editor is loading."
        case .ready: return "Listening on this device only, port \(engine.port)."
        case .failed(let message): return message
        }
    }
}
