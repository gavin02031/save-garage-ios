import SwiftUI
import UniformTypeIdentifiers

struct SaveLibraryView: View {
    @EnvironmentObject private var library: SaveLibrary
    @EnvironmentObject private var engine: EngineController
    @EnvironmentObject private var store: EditorStore
    @Binding var selection: Int

    @State private var importing = false
    @State private var exporting: URL?
    @State private var confirmSendXbox = false

    var body: some View {
        NavigationStack {
            ZStack {
                LeonidaBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if !store.xboxSaves.isEmpty {
                            xboxDownloadedSection
                        }

                        localFilesSection
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Saves")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { importing = true } label: {
                        Image(systemName: "plus.circle.fill")
                    }
                    .tint(LeonidaPalette.magenta)
                }
            }
            .fileImporter(
                isPresented: $importing,
                allowedContentTypes: [.data, .archive, .item, .folder, .zip],
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls): library.importFiles(urls)
                case .failure(let error): library.errorMessage = error.localizedDescription
                }
            }
            .sheet(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } })) {
                if let exporting {
                    ShareSheet(items: [exporting])
                }
            }
            .alert("Send to Xbox Cloud?", isPresented: $confirmSendXbox) {
                Button("Cancel", role: .cancel) {}
                Button("Send to Xbox") {
                    Task { await store.xboxSendToCloud(engine: engine) }
                }
            } message: {
                Text("Push your saved edits back to Xbox Connected Storage. A local backup stays on your iPhone.")
            }
            .alert("Save Garage", isPresented: Binding(
                get: { library.errorMessage != nil },
                set: { if !$0 { library.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { library.errorMessage = nil }
            } message: {
                Text(library.errorMessage ?? "")
            }
        }
    }

    private var xboxDownloadedSection: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Xbox Cloud Saves", systemImage: "cloud.fill")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.lagoon)
                    Spacer()
                    if store.xboxPendingCount > 0 {
                        Text("\(store.xboxPendingCount) edited")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(LeonidaPalette.tangerine)
                    }
                }

                ForEach(Array(store.xboxSaves.enumerated()), id: \.offset) { _, save in
                    Button {
                        Task {
                            let ok = await store.xboxOpenSaveInEditor(slotName: save.str("slot"), engine: engine)
                            if ok { selection = 2 }
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(save.str("title", default: save.str("slot")))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(LeonidaPalette.shell)
                                Text("Slot \(save.str("slot")) · \(save.str("percent", default: ""))")
                                    .font(.caption)
                                    .foregroundStyle(LeonidaPalette.haze)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(LeonidaPalette.smoke)
                        }
                        .padding(12)
                        .background(LeonidaPalette.night800.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
                    }
                }

                if store.xboxEditorActive || store.xboxPendingCount > 0 {
                    Button { confirmSendXbox = true } label: {
                        Label("Send to Xbox", systemImage: "icloud.and.arrow.up.fill")
                    }
                    .buttonStyle(GlassButtonStyle(prominent: true))
                    .disabled(store.isBusy)
                }
            }
        }
    }

    private var localFilesSection: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("On This iPhone", systemImage: "folder.fill")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.shell)
                    Spacer()
                    Button("Import") { importing = true }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LeonidaPalette.magenta)
                }

                if library.files.isEmpty {
                    Text("No local save files imported yet. Download directly from the Xbox Cloud tab, or tap + to import a save from Files.")
                        .font(.subheadline)
                        .foregroundStyle(LeonidaPalette.haze)
                } else {
                    ForEach(library.files, id: \.self) { file in
                        HStack(spacing: 12) {
                            Button { open(file) } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(file.lastPathComponent)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(LeonidaPalette.shell)
                                        .lineLimit(1)
                                    Text(fileSizeString(file))
                                        .font(.caption)
                                        .foregroundStyle(LeonidaPalette.smoke)
                                }
                                Spacer()
                            }
                            Button { exporting = file } label: {
                                Image(systemName: "square.and.arrow.up")
                                    .foregroundStyle(LeonidaPalette.lagoon)
                            }
                            Button(role: .destructive) { library.delete(file) } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(LeonidaPalette.coral)
                            }
                        }
                        .padding(12)
                        .background(LeonidaPalette.night800.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
        }
    }

    private func fileSizeString(_ url: URL) -> String {
        let vals = try? url.resourceValues(forKeys: [.fileSizeKey])
        guard let bytes = vals?.fileSize else { return "Save file" }
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    private func open(_ file: URL) {
        do {
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: file.path, isDirectory: &isDir)
            if isDir.boolValue {
                selection = 2
                return
            }
            let data = try Data(contentsOf: file)
            Task {
                await store.openLocalSave(name: file.lastPathComponent, data: data, engine: engine)
                selection = 2
            }
        } catch {
            library.errorMessage = error.localizedDescription
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
