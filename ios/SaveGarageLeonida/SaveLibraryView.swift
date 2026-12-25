import SwiftUI
import UniformTypeIdentifiers

struct SaveLibraryView: View {
    @EnvironmentObject private var library: SaveLibrary
    @EnvironmentObject private var engine: EngineController
    @Binding var selection: Int
    @State private var importing = false
    @State private var exporting: URL?

    var body: some View {
        NavigationStack {
            ZStack {
                LeonidaBackground()
                List {
                    Section {
                        ForEach(library.files, id: \.absoluteString) { file in
                            Button {
                                open(file)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: file.hasDirectoryPath ? "folder.fill" : "doc.zipper")
                                        .font(.title2)
                                        .foregroundStyle(LeonidaPalette.magenta)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(file.lastPathComponent)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(LeonidaPalette.shell)
                                            .lineLimit(1)
                                        Text(file.hasDirectoryPath ? "FOLDER" : (file.pathExtension.uppercased().isEmpty ? "SAVE FILE" : file.pathExtension.uppercased()))
                                            .font(.caption2)
                                            .foregroundStyle(LeonidaPalette.smoke)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundStyle(LeonidaPalette.haze)
                                }
                            }
                            .listRowBackground(Color.white.opacity(0.06))
                            .swipeActions {
                                Button { exporting = file } label: { Label("Share", systemImage: "square.and.arrow.up") }
                                    .tint(LeonidaPalette.lagoon)
                                Button(role: .destructive) { library.delete(file) } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        Text("ON THIS DEVICE")
                            .foregroundStyle(LeonidaPalette.flamingo)
                    }
                }
                .scrollContentBackground(.hidden)
                .listStyle(.insetGrouped)
                .overlay {
                    if library.files.isEmpty {
                        ContentUnavailableView(
                            "No saves yet",
                            systemImage: "externaldrive",
                            description: Text("Import an Xbox save file, zip or folder to start.")
                        )
                        .foregroundStyle(LeonidaPalette.shell)
                    }
                }
            }
            .navigationTitle("Saves")
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { importing = true } label: {
                        Image(systemName: "plus.circle.fill").font(.title2)
                    }
                    .tint(LeonidaPalette.magenta)
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data, .archive, .item, .folder, .zip], allowsMultipleSelection: true) { result in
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

    private func open(_ file: URL) {
        do {
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: file.path, isDirectory: &isDir)
            if isDir.boolValue {
                selection = 2
                return
            }
            let data = try Data(contentsOf: file)
            engine.pendingOpen = SaveOpenRequest(name: file.lastPathComponent, data: data)
            selection = 2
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
