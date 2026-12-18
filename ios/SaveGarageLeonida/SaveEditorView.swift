import SwiftUI
import UniformTypeIdentifiers

struct SaveEditorView: View {
    @State private var importing = false
    @State private var selectedName: String?
    @State private var header: XboxASAVHeader?
    @State private var errorMessage: String?
    @State private var statusMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                LeonidaBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("LEONIDA • SAVE EDITOR")
                                .font(.caption.weight(.bold))
                                .tracking(2)
                                .foregroundStyle(LeonidaPalette.peach)
                            Text("GTA VI editor")
                                .font(.system(size: 34, weight: .black, design: .rounded))
                            Text("Open an Xbox story-save container and validate its structure before editing.")
                                .foregroundStyle(.white.opacity(0.72))
                        }
                        .padding(.top, 18)

                        Button { importing = true } label: {
                            Label("Open Xbox save", systemImage: "folder.badge.plus")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                                .background(LeonidaPalette.gradient, in: RoundedRectangle(cornerRadius: 18))
                        }
                        .buttonStyle(.plain)

                        if let header {
                            GlassPanel {
                                VStack(alignment: .leading, spacing: 14) {
                                    HStack {
                                        Label("ASAV VALIDATED", systemImage: "checkmark.seal.fill")
                                            .font(.caption.weight(.bold))
                                            .tracking(1)
                                            .foregroundStyle(LeonidaPalette.aqua)
                                        Spacer()
                                        Text(header.platform.uppercased())
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(LeonidaPalette.peach)
                                    }
                                    Text(header.title.isEmpty ? header.slot : header.title)
                                        .font(.title2.weight(.bold))
                                    Text(selectedName ?? header.slot)
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.6))
                                    Divider().overlay(.white.opacity(0.15))
                                    detail("Save slot", header.slot)
                                    detail("Completion", header.completion.isFinite ? String(format: "%.1f%%", header.completion) : "Unknown")
                                    detail("Saved", header.savedAt.formatted(date: .abbreviated, time: .shortened))
                                    detail("Container size", ByteCountFormatter.string(fromByteCount: Int64(header.logicalEnd), countStyle: .file))
                                    detail("ASAV version", String(header.version))
                                }
                            }

                            GlassPanel {
                                VStack(alignment: .leading, spacing: 8) {
                                    Label("Editing engine", systemImage: "wrench.and.screwdriver.fill")
                                        .font(.headline)
                                        .foregroundStyle(LeonidaPalette.peach)
                                    Text("The container header and checksum are now validated natively. The encrypted JSAV payload still needs the verified key material and the ported save-section editor before money, inventory, or stats can be changed.")
                                        .font(.footnote)
                                        .foregroundStyle(.white.opacity(0.78))
                                }
                            }
                        } else {
                            GlassPanel {
                                VStack(alignment: .leading, spacing: 8) {
                                    Label("Ready for a save", systemImage: "doc.viewfinder")
                                        .font(.headline)
                                        .foregroundStyle(LeonidaPalette.peach)
                                    Text("Choose an ASAV file from Files. The editor checks the slot metadata, declared lengths, platform version, and header checksum.")
                                        .foregroundStyle(.white.opacity(0.75))
                                }
                            }
                        }

                        if let statusMessage {
                            Text(statusMessage)
                                .font(.footnote)
                                .foregroundStyle(LeonidaPalette.aqua)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Editor")
            .navigationBarTitleDisplayMode(.inline)
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data, .item], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let data = try Data(contentsOf: url, options: .mappedIfSafe)
                        header = try XboxASAVHeader.parse(data)
                        selectedName = url.lastPathComponent
                        statusMessage = "Container integrity checks passed. No cloud data has been changed."
                        errorMessage = nil
                    } catch {
                        header = nil
                        selectedName = nil
                        errorMessage = error.localizedDescription
                    }
                case .failure(let error):
                    errorMessage = error.localizedDescription
                }
            }
            .alert("Couldn't open save", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func detail(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.white.opacity(0.6))
            Spacer()
            Text(value).fontWeight(.semibold).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
}
