import SwiftUI

struct NativeEditorView: View {
    @EnvironmentObject private var engine: EngineController
    @EnvironmentObject private var store: EditorStore
    @Binding var selection: Int

    @State private var confirmSendXbox = false
    @State private var confirmRestore = false
    @State private var exportedURL: URL?

    var body: some View {
        NavigationStack {
            ZStack {
                LeonidaBackground()

                if engine.phase != .ready {
                    bootingView
                } else if store.activeSlot == nil {
                    emptyStateView
                } else {
                    VStack(spacing: 0) {
                        activeSaveHeader
                        sectionPillBar
                        Divider().overlay(Color.white.opacity(0.08))

                        ScrollView {
                            VStack(alignment: .leading, spacing: 16) {
                                if store.isBusy {
                                    busyBanner
                                }
                                if let status = store.statusBanner, !status.isEmpty {
                                    statusCard(status, isError: false)
                                }
                                if let err = store.errorBanner, !err.isEmpty {
                                    statusCard(err, isError: true)
                                }

                                activeSectionBody
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 14)
                            .padding(.bottom, 32)
                        }
                    }
                }
            }
            .navigationTitle("Editor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbar {
                if store.activeSlot != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            if store.xboxEditorActive {
                                Button {
                                    confirmSendXbox = true
                                } label: {
                                    Label("Send to Xbox", systemImage: "icloud.and.arrow.up.fill")
                                }
                            }
                            Button {
                                Task {
                                    if let url = await store.exportActiveSave(engine: engine) {
                                        exportedURL = url
                                    }
                                }
                            } label: {
                                Label("Export / Share Save", systemImage: "square.and.arrow.up")
                            }
                            if !store.drafts.isEmpty {
                                Button(role: .destructive) {
                                    store.drafts = SaveDrafts()
                                    store.statusBanner = "Discarded unsaved edits."
                                } label: {
                                    Label("Discard Unsaved Changes", systemImage: "arrow.uturn.backward")
                                }
                            }
                            Button(role: .destructive) {
                                confirmRestore = true
                            } label: {
                                Label("Restore Original Save", systemImage: "clock.arrow.circlepath")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle.fill")
                                .foregroundStyle(LeonidaPalette.shell)
                        }
                    }
                }
            }
            .task {
                if engine.phase == .ready {
                    await store.refreshState(engine: engine)
                    if store.activeSlot != nil {
                        await store.loadCoreSlotData(engine: engine)
                        await store.loadSectionData(store.activeSection, engine: engine)
                    }
                }
            }
            .onChange(of: store.activeSection) { _, newSec in
                Task { await store.loadSectionData(newSec, engine: engine) }
            }
            .sheet(isPresented: Binding(get: { exportedURL != nil }, set: { if !$0 { exportedURL = nil } })) {
                if let exportedURL {
                    ShareSheet(items: [exportedURL])
                }
            }
            .alert("Send to Xbox Cloud?", isPresented: $confirmSendXbox) {
                Button("Cancel", role: .cancel) {}
                Button("Send to Xbox") {
                    Task { await store.xboxSendToCloud(engine: engine) }
                }
            } message: {
                Text("Save any pending edits and upload this GTA VI save straight back to Xbox Connected Storage.")
            }
            .alert("Restore Original Save?", isPresented: $confirmRestore) {
                Button("Cancel", role: .cancel) {}
                Button("Restore Original", role: .destructive) {
                    Task { await store.restoreOriginal(engine: engine) }
                }
            } message: {
                Text("Undo all saved edits on this slot and return it to its original bytes.")
            }
        }
    }

    private var bootingView: some View {
        GlassPanel {
            VStack(spacing: 12) {
                ProgressView().tint(LeonidaPalette.magenta)
                Text("Starting Save Garage 1.69.1 Engine...")
                    .font(.headline)
                    .foregroundStyle(LeonidaPalette.shell)
            }
        }
        .padding(24)
    }

    private var emptyStateView: some View {
        ScrollView {
            VStack(spacing: 18) {
                GlassPanel {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("No Save Open Yet", systemImage: "slider.horizontal.3")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(LeonidaPalette.shell)
                        Text("Download your GTA VI saves directly from Xbox Cloud on this iPhone, or open a local save from the Saves tab to launch the full native Liquid Glass editor.")
                            .font(.subheadline)
                            .foregroundStyle(LeonidaPalette.haze)

                        Button {
                            selection = 3
                        } label: {
                            Label("Download from Xbox Cloud", systemImage: "icloud.and.arrow.down.fill")
                        }
                        .buttonStyle(GlassButtonStyle(prominent: true))

                        Button {
                            selection = 1
                        } label: {
                            Label("Open from Saves", systemImage: "externaldrive.fill")
                        }
                        .buttonStyle(GlassButtonStyle())
                    }
                }
            }
            .padding(20)
        }
    }

    private var activeSaveHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                if store.slots.count > 1 {
                    Menu {
                        ForEach(Array(store.slots.enumerated()), id: \.offset) { _, sl in
                            Button {
                                Task { await store.selectSlot(sl.str("file"), engine: engine) }
                            } label: {
                                let title = sl.str("subtitle", default: sl.str("inner", default: sl.str("file")))
                                Text("\(title) (\(sl.str("inner")))")
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(activeSaveTitle)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(LeonidaPalette.shell)
                                    .lineLimit(1)
                                Text(activeSaveSubtitle)
                                    .font(.caption2)
                                    .foregroundStyle(LeonidaPalette.flamingo)
                            }
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption)
                                .foregroundStyle(LeonidaPalette.smoke)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(activeSaveTitle)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(LeonidaPalette.shell)
                            .lineLimit(1)
                        Text(activeSaveSubtitle)
                            .font(.caption2)
                            .foregroundStyle(LeonidaPalette.flamingo)
                    }
                }

                Spacer()

                if store.drafts.count > 0 {
                    Text("\(store.drafts.count) unsaved")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(LeonidaPalette.night950)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(LeonidaPalette.tangerine, in: Capsule())
                }

                Button {
                    Task { _ = await store.saveEdits(engine: engine) }
                } label: {
                    Text("Save")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(store.drafts.isEmpty ? LeonidaPalette.smoke : LeonidaPalette.night950)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background {
                            if store.drafts.isEmpty {
                                Capsule().fill(LeonidaPalette.night800)
                            } else {
                                Capsule().fill(LeonidaPalette.sunset)
                            }
                        }
                }
                .disabled(store.drafts.isEmpty || store.isBusy)

                if store.xboxEditorActive {
                    Button {
                        confirmSendXbox = true
                    } label: {
                        Image(systemName: "icloud.and.arrow.up.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(LeonidaPalette.lagoon)
                            .padding(7)
                            .background(LeonidaPalette.night800, in: Circle())
                    }
                    .disabled(store.isBusy)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 6)
        }
        .background(LeonidaPalette.night900.opacity(0.65))
    }

    private var activeSaveTitle: String {
        guard let sl = store.activeSlot else { return "Save" }
        let sub = sl.str("subtitle")
        return sub.isEmpty ? sl.str("inner", default: sl.str("file")) : sub
    }

    private var activeSaveSubtitle: String {
        guard let sl = store.activeSlot else { return "" }
        var parts = [sl.str("inner", default: sl.str("file"))]
        let pct = sl.str("percent")
        if !pct.isEmpty { parts.append(pct) }
        if sl.boolVal("modified") { parts.append("Modified") }
        return parts.joined(separator: " · ")
    }

    private var sectionPillBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(EditorSection.allCases) { sec in
                    let isSelected = store.activeSection == sec
                    Button {
                        store.activeSection = sec
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: sec.icon)
                                .font(.caption.weight(.semibold))
                            Text(sec.title)
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(isSelected ? LeonidaPalette.night950 : LeonidaPalette.shell)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background {
                            if isSelected {
                                Capsule().fill(LeonidaPalette.sunset)
                            } else {
                                Capsule().fill(LeonidaPalette.night800.opacity(0.75))
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(LeonidaPalette.night900.opacity(0.45))
    }

    private var busyBanner: some View {
        GlassPanel(padding: 12) {
            HStack(spacing: 10) {
                ProgressView().tint(LeonidaPalette.magenta)
                Text(store.busyMessage.isEmpty ? "Working..." : store.busyMessage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(LeonidaPalette.shell)
                Spacer()
            }
        }
    }

    private func statusCard(_ text: String, isError: Bool) -> some View {
        GlassPanel(padding: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(isError ? LeonidaPalette.coral : LeonidaPalette.cash)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(isError ? LeonidaPalette.coral : LeonidaPalette.shell)
                Spacer()
                Button {
                    if isError { store.errorBanner = nil } else { store.statusBanner = nil }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                        .foregroundStyle(LeonidaPalette.smoke)
                }
            }
        }
    }

    @ViewBuilder
    private var activeSectionBody: some View {
        if store.loadingSection == store.activeSection {
            GlassPanel {
                HStack(spacing: 10) {
                    ProgressView().tint(LeonidaPalette.magenta)
                    Text("Loading \(store.activeSection.title)...")
                        .foregroundStyle(LeonidaPalette.haze)
                    Spacer()
                }
            }
        } else {
            switch store.activeSection {
            case .overview: OverviewSectionView()
            case .money: MoneySectionView()
            case .ammo: GunsAmmoSectionView()
            case .consumables: ConsumablesSectionView()
            case .wardrobe: WardrobeSectionView()
            case .npcswap: NPCSwapSectionView()
            case .body: BodySlidersSectionView()
            case .garage: GarageSectionView()
            case .stats: StatsSectionView()
            case .completion: CompletionSectionView()
            case .missions: MissionsSectionView()
            case .world: WorldSectionView()
            case .teleport: TeleportSectionView()
            case .allStats: AllStatsSectionView()
            case .saveData: SaveDataSectionView()
            case .trophies: TrophiesSectionView()
            case .fix: FixBackupsSectionView()
            }
        }
    }
}
