import SwiftUI

// MARK: - 14. All Stats Section

struct AllStatsSectionView: View {
    static func intAt(_ values: [Any], _ index: Int) -> Int {
        guard index >= 0, index < values.count else { return 0 }
        if let i = values[index] as? Int { return i }
        if let n = values[index] as? NSNumber { return n.intValue }
        if let s = values[index] as? String, let i = Int(s) { return i }
        return 0
    }

    @EnvironmentObject private var store: EditorStore
    @State private var search = ""

    var body: some View {
        let groups = store.allStatsData.dictArray("groups")

        VStack(alignment: .leading, spacing: 14) {
            GlassPanel {
                VStack(alignment: .leading, spacing: 8) {
                    Label("All Save Stats", systemImage: "magnifyingglass")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.shell)
                    TextField("Search stat key or label...", text: $search)
                        .textFieldStyle(.roundedBorder)
                }
            }

            let matching = groups.filter { g in
                search.isEmpty ||
                g.str("key").localizedCaseInsensitiveContains(search) ||
                g.str("label").localizedCaseInsensitiveContains(search)
            }

            if matching.isEmpty {
                GlassPanel {
                    Text(groups.isEmpty ? "No stats table loaded." : "No stat groups match '\(search)'.")
                        .font(.subheadline)
                        .foregroundStyle(LeonidaPalette.haze)
                }
            } else {
                ForEach(Array(matching.prefix(50).enumerated()), id: \.offset) { _, group in
                    let gKey = group.str("key")
                    let values = (group["value"] as? [Any]) ?? []
                    let bases = group.stringArray("base")
                    GlassPanel(padding: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(group.str("label", default: gKey))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(LeonidaPalette.lagoon)
                            ForEach(0..<min(values.count, 12), id: \.self) { rowIdx in
                                let rowKey = "\(gKey):\(rowIdx)"
                                let baseName = rowIdx < bases.count ? bases[rowIdx] : "Row \(rowIdx)"
                                let currentStr: String = {
                                    if let draft = store.drafts.stats[rowKey] {
                                        return draft["newValue"] != nil ? draft.str("newValue") : draft.str("value")
                                    }
                                    if let saved = store.appliedStat(group: gKey, row: rowIdx), saved["newValue"] != nil {
                                        return saved.str("newValue")
                                    }
                                    return "\(values[rowIdx])"
                                }()
                                HStack {
                                    Text(baseName)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(LeonidaPalette.haze)
                                        .lineLimit(1)
                                    Spacer()
                                    TextField("Value", text: Binding(
                                        get: { currentStr },
                                        set: { newVal in
                                            if let num = Double(newVal) {
                                                let bases = (group["base"] as? [Any]) ?? []
                                                let quals = (group["qual"] as? [Any]) ?? []
                                                let owners = (group["owner"] as? [Any]) ?? []
                                                store.drafts.stats[rowKey] = [
                                                    "group": gKey,
                                                    "row": rowIdx,
                                                    "base": Self.intAt(bases, rowIdx),
                                                    "qual": Self.intAt(quals, rowIdx),
                                                    "owner": Self.intAt(owners, rowIdx),
                                                    "value": values[rowIdx],
                                                    "newValue": newVal.contains(".") ? num : Int(num)
                                                ]
                                            }
                                        }
                                    ))
                                    .frame(width: 90)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.caption.monospacedDigit())
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 15. Save Data Raw Browser Section

struct SaveDataSectionView: View {
    @EnvironmentObject private var engine: EngineController
    @EnvironmentObject private var store: EditorStore

    @State private var selectedSectionHex: String?
    @State private var nodePath: [String] = []
    @State private var nodeData: [String: Any] = [:]
    @State private var loadingNode = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GlassPanel {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("Raw Save Data Browser", systemImage: "doc.text.magnifyingglass")
                            .font(.headline)
                            .foregroundStyle(LeonidaPalette.shell)
                        Spacer()
                        if selectedSectionHex != nil {
                            Button("Back") {
                                if !nodePath.isEmpty {
                                    nodePath.removeLast()
                                    Task { await loadNode() }
                                } else {
                                    selectedSectionHex = nil
                                    nodeData = [:]
                                }
                            }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(LeonidaPalette.magenta)
                        }
                    }
                    Text(selectedSectionHex == nil
                         ? "Inspect any binary JSON section inside the decrypted GTA VI save."
                         : "Section 0x\(selectedSectionHex ?? "") · /\(nodePath.joined(separator: "/"))")
                        .font(.caption.monospaced())
                        .foregroundStyle(LeonidaPalette.haze)
                }
            }

            if selectedSectionHex == nil {
                ForEach(Array(store.saveDataSections.enumerated()), id: \.offset) { _, sec in
                    let hex = sec.str("hex", default: sec.str("id"))
                    Button {
                        selectedSectionHex = hex
                        nodePath = []
                        Task { await loadNode() }
                    } label: {
                        GlassPanel(padding: 14) {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(sec.str("name", default: "Section 0x\(hex)"))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(LeonidaPalette.shell)
                                    Text("0x\(hex) · \(sec.intVal("size")) bytes")
                                        .font(.caption.monospaced())
                                        .foregroundStyle(LeonidaPalette.smoke)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(LeonidaPalette.smoke)
                            }
                        }
                    }
                }
            } else if loadingNode {
                GlassPanel {
                    ProgressView().tint(LeonidaPalette.magenta)
                }
            } else {
                let members = nodeData.dictArray("members")
                GlassPanel {
                    VStack(alignment: .leading, spacing: 8) {
                        if members.isEmpty {
                            Text(nodeData.str("value", default: "Empty or leaf node"))
                                .font(.caption.monospaced())
                                .foregroundStyle(LeonidaPalette.shell)
                        } else {
                            ForEach(Array(members.prefix(100).enumerated()), id: \.offset) { _, m in
                                let key = m.str("key", default: m.str("name"))
                                let expandable = m.boolVal("container") || m.str("kind") == "object" || m.str("kind") == "array"
                                Button {
                                    if expandable {
                                        nodePath.append(key)
                                        Task { await loadNode() }
                                    }
                                } label: {
                                    HStack {
                                        Text(key)
                                            .font(.caption.weight(.semibold).monospaced())
                                            .foregroundStyle(LeonidaPalette.flamingo)
                                        Spacer()
                                        Text(m.str("preview", default: m.str("value")))
                                            .font(.caption.monospaced())
                                            .foregroundStyle(LeonidaPalette.haze)
                                            .lineLimit(1)
                                        if expandable {
                                            Image(systemName: "chevron.right")
                                                .font(.caption2)
                                                .foregroundStyle(LeonidaPalette.smoke)
                                        }
                                    }
                                    .padding(8)
                                    .background(LeonidaPalette.night800.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func loadNode() async {
        guard let file = store.activeSlot?.str("file"), let hex = selectedSectionHex else { return }
        loadingNode = true
        defer { loadingNode = false }
        let pathJson = (try? JSONSerialization.data(withJSONObject: nodePath)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        if let res = try? await store.api.getJSON(engine: engine, path: "/api/savedata", query: [
            URLQueryItem(name: "file", value: file),
            URLQueryItem(name: "section", value: hex),
            URLQueryItem(name: "path", value: pathJson)
        ]) {
            nodeData = res
        }
    }
}

// MARK: - 16. Trophies Section

struct TrophiesSectionView: View {
    @EnvironmentObject private var store: EditorStore
    @State private var gradeFilter = "all"

    var body: some View {
        let trophies = store.trophiesData.dictArray("trophies")
        let summary = store.trophiesData.dict("summary")
        let filtered = trophies.filter { t in
            gradeFilter == "all" || t.str("grade").lowercased() == gradeFilter
        }

        VStack(alignment: .leading, spacing: 14) {
            GlassPanel {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Story Trophies", systemImage: "trophy.fill")
                            .font(.headline)
                            .foregroundStyle(LeonidaPalette.gold)
                        Spacer()
                        Text("\(summary.intVal("settableDone")) / \(summary.intVal("settable")) settable done")
                            .font(.caption)
                            .foregroundStyle(LeonidaPalette.cash)
                    }
                    Picker("Grade", selection: $gradeFilter) {
                        Text("All").tag("all")
                        Text("Gold").tag("gold")
                        Text("Silver").tag("silver")
                        Text("Bronze").tag("bronze")
                    }
                    .pickerStyle(.segmented)
                }
            }

            ForEach(Array(filtered.enumerated()), id: \.offset) { _, tr in
                let state = tr.str("state")
                let done = state == "done"
                GlassPanel(padding: 14) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: done ? "trophy.fill" : "trophy")
                            .foregroundStyle(gradeColor(tr.str("grade")))
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(tr.str("name", default: tr.str("title")))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(LeonidaPalette.shell)
                            Text(tr.str("detail", default: tr.str("description")))
                                .font(.caption)
                                .foregroundStyle(LeonidaPalette.haze)
                        }
                        Spacer()
                        Text(done ? "DONE" : tr.str("grade").uppercased())
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(done ? LeonidaPalette.cash : gradeColor(tr.str("grade")))
                    }
                }
            }
        }
    }

    private func gradeColor(_ grade: String) -> Color {
        switch grade.lowercased() {
        case "platinum": return LeonidaPalette.lagoon
        case "gold": return LeonidaPalette.gold
        case "silver": return LeonidaPalette.haze
        default: return LeonidaPalette.tangerine
        }
    }
}

// MARK: - 17. Fix & Backups Section

struct FixBackupsSectionView: View {
    @EnvironmentObject private var engine: EngineController
    @EnvironmentObject private var store: EditorStore
    @State private var confirmRestore = false

    var body: some View {
        let house = store.garageData.dict("house")

        VStack(alignment: .leading, spacing: 14) {
            GlassPanel {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Save Repairs & Fixes", systemImage: "wrench.and.screwdriver.fill")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.tangerine)

                    Toggle("Fix weapon variants (make owned variants equippable)", isOn: $store.drafts.fixVariants)
                        .font(.subheadline)
                        .tint(LeonidaPalette.magenta)

                    Toggle("Repair Lucia's inventory rows", isOn: Binding(
                        get: { store.drafts.fixInventory.contains("lucia") },
                        set: { if $0 { store.drafts.fixInventory.insert("lucia") } else { store.drafts.fixInventory.remove("lucia") } }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.magenta)

                    Toggle("Repair Jason's inventory rows", isOn: Binding(
                        get: { store.drafts.fixInventory.contains("jason") },
                        set: { if $0 { store.drafts.fixInventory.insert("jason") } else { store.drafts.fixInventory.remove("jason") } }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.magenta)

                    Toggle("Strip Lucia's shop piercings from NPC look records", isOn: Binding(
                        get: { store.drafts.lookPiercings.boolVal("lucia") },
                        set: { if $0 { store.drafts.lookPiercings["lucia"] = true } else { store.drafts.lookPiercings.removeValue(forKey: "lucia") } }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.magenta)

                    if house.boolVal("canRestore") {
                        Toggle("Restore Jason's Key Lento Safehouse", isOn: Binding(
                            get: { store.drafts.restoreSafehouse != nil },
                            set: { store.drafts.restoreSafehouse = $0 ? ["experimental": true, "restore": true] : nil }
                        ))
                        .font(.subheadline)
                        .tint(LeonidaPalette.magenta)
                    }
                }
            }

            GlassPanel {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Backups & Undo", systemImage: "clock.arrow.circlepath")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.lagoon)

                    Button {
                        confirmRestore = true
                    } label: {
                        Label("Restore Original Save Slot", systemImage: "arrow.uturn.backward.circle.fill")
                    }
                    .buttonStyle(GlassButtonStyle())

                    if !store.xboxBackups.isEmpty {
                        Divider().overlay(Color.white.opacity(0.08))
                        Text("Local Xbox Cloud Backups (\(store.xboxBackups.count))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(LeonidaPalette.shell)
                        ForEach(Array(store.xboxBackups.prefix(8).enumerated()), id: \.offset) { _, b in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(b.str("label", default: b.str("id")))
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(LeonidaPalette.shell)
                                    Text(b.str("at", default: b.str("folder")))
                                        .font(.caption2)
                                        .foregroundStyle(LeonidaPalette.smoke)
                                }
                                Spacer()
                            }
                            .padding(8)
                            .background(LeonidaPalette.night800.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
        }
        .alert("Restore Original Save?", isPresented: $confirmRestore) {
            Button("Cancel", role: .cancel) {}
            Button("Restore", role: .destructive) {
                Task { await store.restoreOriginal(engine: engine) }
            }
        } message: {
            Text("This reverts the active save slot back to its pre-edit bytes.")
        }
    }
}
