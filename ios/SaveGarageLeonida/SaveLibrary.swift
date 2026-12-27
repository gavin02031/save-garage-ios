import Foundation
import SwiftUI

@MainActor
final class SaveLibrary: ObservableObject {
    @Published private(set) var files: [URL] = []
    @Published var errorMessage: String?

    var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Garage Saves", isDirectory: true)
    }

    init() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        refresh()
    }

    func refresh() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            files = try FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey]
            ).filter { !$0.lastPathComponent.hasPrefix(".") }
                .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func importFiles(_ urls: [URL]) {
        for source in urls {
            let access = source.startAccessingSecurityScopedResource()
            defer { if access { source.stopAccessingSecurityScopedResource() } }
            do {
                let destination = uniqueDestination(for: source.lastPathComponent)
                try FileManager.default.copyItem(at: source, to: destination)
            } catch {
                errorMessage = "Couldn't import \(source.lastPathComponent): \(error.localizedDescription)"
            }
        }
        refresh()
    }

    func delete(_ url: URL) {
        do {
            try FileManager.default.removeItem(at: url)
            refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func uniqueDestination(for name: String) -> URL {
        let base = URL(fileURLWithPath: name)
        var candidate = folder.appendingPathComponent(name)
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            let stem = base.deletingPathExtension().lastPathComponent
            let ext = base.pathExtension
            candidate = folder.appendingPathComponent(ext.isEmpty ? "\(stem) (\(index))" : "\(stem) (\(index)).\(ext)")
            index += 1
        }
        return candidate
    }
}
