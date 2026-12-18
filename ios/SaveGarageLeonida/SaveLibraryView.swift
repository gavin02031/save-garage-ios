import SwiftUI
import UniformTypeIdentifiers

struct SaveLibraryView: View {
    @EnvironmentObject private var library: SaveLibrary
    @State private var importing = false

    var body: some View {
        NavigationStack {
            ZStack {
                LeonidaBackground()
                List {
                    Section {
                        ForEach(library.files, id: \.absoluteString) { file in
                            HStack(spacing: 12) {
                                Image(systemName: "doc.zipper")
                                    .font(.title2)
                                    .foregroundStyle(LeonidaPalette.hotPink)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(file.lastPathComponent)
                                        .font(.subheadline.weight(.semibold))
                                        .lineLimit(1)
                                    Text(file.pathExtension.uppercased().isEmpty ? "SAVE FILE" : file.pathExtension.uppercased())
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                ShareLink(item: file) {
                                    Image(systemName: "square.and.arrow.up")
                                }
                                .tint(LeonidaPalette.hotPink)
                            }
                            .listRowBackground(.ultraThinMaterial)
                            .swipeActions {
                                Button(role: .destructive) { library.delete(file) } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        Text("ON THIS IPHONE")
                    }
                }
                .scrollContentBackground(.hidden)
                .listStyle(.insetGrouped)
                .overlay {
                    if library.files.isEmpty {
                        ContentUnavailableView(
                            "No saves yet",
                            systemImage: "externaldrive",
                            description: Text("Import a save file to start your mobile library.")
                        )
                    }
                }
            }
            .navigationTitle("Save Library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { importing = true } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                    }
                    .tint(LeonidaPalette.hotPink)
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data, .archive, .item], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls): library.importFiles(urls)
                case .failure(let error): library.errorMessage = error.localizedDescription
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
}
