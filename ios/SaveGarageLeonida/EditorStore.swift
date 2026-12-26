import Foundation
import SwiftUI

enum EditorSection: String, CaseIterable, Identifiable {
    case overview
    case money
    case ammo
    case consumables
    case wardrobe
    case npcswap
    case body
    case garage
    case stats
    case completion
    case missions
    case world
    case teleport
    case allStats
    case saveData
    case trophies
    case fix

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .money: return "Money"
        case .ammo: return "Guns & Ammo"
        case .consumables: return "Consumables"
        case .wardrobe: return "Wardrobe"
        case .npcswap: return "NPC Swap"
        case .body: return "Body Sliders"
        case .garage: return "Garage"
        case .stats: return "Stats"
        case .completion: return "Completion"
        case .missions: return "Missions"
        case .world: return "World"
        case .teleport: return "Teleport"
        case .allStats: return "All Stats"
        case .saveData: return "Save Data"
        case .trophies: return "Trophies"
        case .fix: return "Fix & Backups"
        }
    }

    var icon: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.67percent"
        case .money: return "dollarsign.circle.fill"
        case .ammo: return "scope"
        case .consumables: return "cross.case.fill"
        case .wardrobe: return "tshirt.fill"
        case .npcswap: return "person.2.fill"
        case .body: return "slider.horizontal.3"
        case .garage: return "car.fill"
        case .stats: return "chart.bar.fill"
        case .completion: return "checklist.checked"
        case .missions: return "flag.checkered"
        case .world: return "globe.americas.fill"
        case .teleport: return "mappin.and.ellipse"
        case .allStats: return "magnifyingglass"
        case .saveData: return "doc.text.magnifyingglass"
        case .trophies: return "trophy.fill"
        case .fix: return "wrench.and.screwdriver.fill"
        }
    }

    var subtitle: String {
        switch self {
        case .overview: return "Lucia, Jason, Bank & active save summary"
        case .money: return "Bank, Family Savings, cash, bed stash & BuckMe"
        case .ammo: return "Weapons, ammo sliders, finishes, mods & legendary kits"
        case .consumables: return "Health kits, snacks, armour & carry limits"
        case .wardrobe: return "Clothing unlocks, outfits, story hair, barber, tattoos & nails"
        case .npcswap: return "Play as other characters with custom face, hair & body"
        case .body: return "Weight, muscle, chest, butt, hips & shareable body codes"
        case .garage: return "Vehicles, plates, upgrades, bulletproof, mods & properties"
        case .stats: return "Featured character stats & progression counters"
        case .completion: return "100% checklist, stunts, cheats, awards & story fixes"
        case .missions: return "Chapter-by-chapter story mission progress & medals"
        case .world: return "Time, health, armour, skills, criminal profile, relationship & map"
        case .teleport: return "Player coordinates, Leonida landmarks & ground height"
        case .allStats: return "Search and edit every stat row in the save"
        case .saveData: return "Browse raw save sections and JSON records"
        case .trophies: return "Story trophies by grade & one-tap unlock prep"
        case .fix: return "Safehouse restore, inventory repair, undo & cloud backups"
        }
    }
}

/// Holds unsaved edits for the currently active save slot before POST /api/patch.
struct SaveDrafts {
    var money: [String: [String: Any]] = [:]
    var ammo: [String: [String: Any]] = [:]
    var guns: [String: Any] = [:]
    var consumables: [String: Any] = [:]
    var missingAmmo: [String: Any] = [:]
    var world: [String: Any] = [:]
    var charLooks: [String: Any] = [:]
    var itemsAdd: [String: [String: Any]] = [:]
    var outfits: [String: Any] = [:]
    var storyHair: [String: Any] = [:]
    var tattoos: [String: Any] = [:]
    var barber: [String: Any] = [:]
    var nails: [String: Any] = [:]
    var eyeColour: [String: Any] = [:]
    var garage: [String: Any] = [:]
    var stats: [String: [String: Any]] = [:]
    var completion: [String: Any] = [:]
    var fixInventory: Set<String> = []
    var fixVariants: Bool = false
    var restoreSafehouse: [String: Any]?
    var lookPiercings: [String: Any] = [:]
    var raw: [String: [String: Any]] = [:]

    var count: Int {
        var n = money.count + ammo.count + stats.count + itemsAdd.count + raw.count + fixInventory.count
        if fixVariants { n += 1 }
        if restoreSafehouse != nil { n += 1 }
        if !guns.isEmpty { n += 1 }
        if !consumables.isEmpty { n += 1 }
        if !missingAmmo.isEmpty { n += 1 }
        if !world.isEmpty { n += world.count }
        if !charLooks.isEmpty { n += 1 }
        if !outfits.isEmpty { n += 1 }
        if !storyHair.isEmpty { n += 1 }
        if !tattoos.isEmpty { n += 1 }
        if !barber.isEmpty { n += 1 }
        if !nails.isEmpty { n += 1 }
        if !eyeColour.isEmpty { n += 1 }
        if !garage.isEmpty { n += 1 }
        if !completion.isEmpty { n += completion.count }
        if !lookPiercings.isEmpty { n += 1 }
        return n
    }

    var isEmpty: Bool { count == 0 }

    static func mergeRows(_ saved: [[String: Any]], _ draft: [[String: Any]], keys: [String]) -> [[String: Any]] {
        func id(_ row: [String: Any]) -> String {
            keys.map { row.str($0) }.joined(separator: ":")
        }
        var merged: [String: [String: Any]] = [:]
        var order: [String] = []
        for row in saved + draft {
            let key = id(row)
            if merged[key] == nil { order.append(key) }
            merged[key] = row
        }
        return order.compactMap { merged[$0] }
    }

    func toPatchPayload(slot: String, selectionId: String, applied: [String: Any] = [:]) -> [String: Any] {
        // Each save is applied to the original slot, so previously saved money/ammo/stats edits
        // must be sent again unless this draft replaces that same row.
        var body: [String: Any] = [
            "slot": slot,
            "selectionId": selectionId,
            "money": Self.mergeRows(applied.dictArray("money"), Array(money.values), keys: ["inv", "idx"]),
            "ammo": Self.mergeRows(applied.dictArray("ammo"), Array(ammo.values), keys: ["inv", "idx"]),
            "stats": Self.mergeRows(applied.dictArray("stats"), Array(stats.values), keys: ["group", "row"])
        ]
        if !guns.isEmpty { body["guns"] = guns }
        if !consumables.isEmpty { body["consumables"] = consumables }
        if !missingAmmo.isEmpty { body["missingAmmo"] = missingAmmo }
        if !world.isEmpty { body["world"] = world }
        if !charLooks.isEmpty {
            var cl = charLooks
            cl["experimental"] = true
            body["charLooks"] = cl
        }
        if !itemsAdd.isEmpty { body["items"] = ["add": Array(itemsAdd.values)] }
        if !outfits.isEmpty { body["outfits"] = outfits }
        if !storyHair.isEmpty { body["storyHair"] = storyHair }
        if !tattoos.isEmpty { body["tattoos"] = tattoos }
        if !barber.isEmpty { body["barber"] = barber }
        if !nails.isEmpty { body["nails"] = nails }
        if !eyeColour.isEmpty {
            var ec = eyeColour
            ec["experimental"] = true
            body["eyeColour"] = ec
        }
        if !garage.isEmpty { body["garage"] = garage }
        if !completion.isEmpty { body["completion"] = completion }
        if !fixInventory.isEmpty { body["fixInventory"] = ["characters": Array(fixInventory)] }
        if fixVariants { body["fixVariants"] = true }
        if let sh = restoreSafehouse { body["restoreSafehouse"] = sh }
        if !lookPiercings.isEmpty {
            var lp = lookPiercings
            lp["experimental"] = true
            body["lookPiercings"] = lp
        }
        if !raw.isEmpty { body["raw"] = Array(raw.values) }
        return body
    }
}

@MainActor
final class EditorStore: ObservableObject {
    let api = SaveGarageAPIClient()

    @Published var appState: [String: Any] = [:]
    @Published var activeSlotFile: String?
    @Published var activeSection: EditorSection = .overview
    @Published var drafts = SaveDrafts()

    // Cached per-slot payloads
    @Published var slotDetail: [String: Any] = [:]
    @Published var worldData: [String: Any] = [:]
    @Published var garageData: [String: Any] = [:]
    @Published var garageModsData: [String: Any] = [:]
    @Published var completionData: [String: Any] = [:]
    @Published var trophiesData: [String: Any] = [:]
    @Published var missionsData: [String: Any] = [:]
    @Published var itemsData: [String: Any] = [:]
    @Published var itemsCatalog: [String: Any] = [:]
    @Published var charLooksNow: [String: Any] = [:]
    @Published var charLooksPresets: [String: Any] = [:]
    @Published var outfitEditorData: [String: Any] = [:]
    @Published var allStatsData: [String: Any] = [:]
    @Published var saveDataSections: [[String: Any]] = []
    @Published var xboxBackups: [[String: Any]] = []
    /// True only when several Xbox titles came back and none of them is Grand Theft Auto VI.
    @Published var xboxNeedsTitleChoice = false

    // Busy / feedback state
    @Published var isBusy = false
    @Published var busyMessage = ""
    @Published var loadingSection: EditorSection?
    @Published var statusBanner: String?
    @Published var errorBanner: String?

    var slots: [[String: Any]] {
        appState.dictArray("slots")
    }

    var selectionId: String {
        appState.str("selectionId")
    }

    var activeSlot: [String: Any]? {
        if let file = activeSlotFile, let match = slots.first(where: { $0.str("file") == file }) {
            return match
        }
        return slots.first
    }

    var xboxCloud: [String: Any] {
        appState.dict("xboxCloud")
    }

    var xboxIdentity: [String: Any] {
        let id = xboxCloud.dict("identity")
        if !id.isEmpty { return id }
        return xboxCloud.dict("iosSession")
    }

    var xboxGamertag: String {
        let g = xboxIdentity.str("gamertag")
        if !g.isEmpty { return g }
        return xboxCloud.dict("iosSession").str("gamertag")
    }

    var xboxXuid: String {
        let x = xboxIdentity.str("xuid")
        if !x.isEmpty { return x }
        return xboxCloud.dict("iosSession").str("xuid")
    }

    var xboxSaves: [[String: Any]] {
        xboxCloud.dictArray("saves")
    }

    var xboxGames: [[String: Any]] {
        xboxCloud.dictArray("games")
    }

    var xboxConnected: Bool {
        xboxCloud.boolVal("connected")
    }

    var xboxEditorActive: Bool {
        xboxCloud.boolVal("editorActive")
    }

    var xboxPendingCount: Int {
        xboxCloud.intVal("pending")
    }

    var xboxCanRestore: Bool {
        xboxCloud.boolVal("canRestore")
    }

    func applyState(_ state: [String: Any]) {
        appState = state
        let currentSlots = state.dictArray("slots")
        if let active = activeSlotFile, currentSlots.contains(where: { $0.str("file") == active }) {
            // keep current selection
        } else {
            activeSlotFile = currentSlots.first?.str("file")
        }
    }

    func refreshState(engine: EngineController) async {
        guard engine.phase == .ready else { return }
        do {
            let state = try await api.getJSON(engine: engine, path: "/api/state")
            applyState(state)
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    func selectSlot(_ file: String, engine: EngineController) async {
        guard file != activeSlotFile else { return }
        activeSlotFile = file
        drafts = SaveDrafts()
        clearSlotCaches()
        await loadCoreSlotData(engine: engine)
        await loadSectionData(activeSection, engine: engine)
    }

    func clearSlotCaches() {
        slotDetail = [:]
        worldData = [:]
        garageData = [:]
        completionData = [:]
        trophiesData = [:]
        missionsData = [:]
        itemsData = [:]
        charLooksNow = [:]
        outfitEditorData = [:]
        allStatsData = [:]
        saveDataSections = []
    }

    func loadCoreSlotData(engine: EngineController) async {
        guard engine.phase == .ready, let file = activeSlot?.str("file"), !file.isEmpty else { return }
        let q = [URLQueryItem(name: "file", value: file)]
        async let detailReq = api.getJSON(engine: engine, path: "/api/slot", query: q)
        async let worldReq = api.getJSON(engine: engine, path: "/api/world", query: q)
        if let detail = try? await detailReq { slotDetail = detail }
        if let world = try? await worldReq { worldData = world }
    }

    func loadSectionData(_ section: EditorSection, engine: EngineController, force: Bool = false) async {
        guard engine.phase == .ready, let file = activeSlot?.str("file"), !file.isEmpty else { return }
        let q = [URLQueryItem(name: "file", value: file)]
        loadingSection = section
        defer { loadingSection = nil }

        do {
            switch section {
            case .overview, .money, .ammo, .consumables, .stats:
                if force || slotDetail.isEmpty {
                    slotDetail = try await api.getJSON(engine: engine, path: "/api/slot", query: q)
                }
                if force || worldData.isEmpty {
                    worldData = try await api.getJSON(engine: engine, path: "/api/world", query: q)
                }
            case .world, .teleport:
                if force || worldData.isEmpty {
                    worldData = try await api.getJSON(engine: engine, path: "/api/world", query: q)
                }
            case .wardrobe:
                if force || itemsData.isEmpty {
                    itemsData = try await api.getJSON(engine: engine, path: "/api/items", query: q)
                }
                if itemsCatalog.isEmpty {
                    itemsCatalog = try await api.getJSON(engine: engine, path: "/api/items/catalog")
                }
                if force || outfitEditorData.isEmpty {
                    outfitEditorData = (try? await api.getJSON(engine: engine, path: "/api/outfit-editor", query: q)) ?? [:]
                }
            case .npcswap, .body:
                if force || charLooksNow.isEmpty {
                    charLooksNow = (try? await api.getJSON(engine: engine, path: "/api/charlooks/now", query: q)) ?? [:]
                }
                if charLooksPresets.isEmpty {
                    charLooksPresets = (try? await api.getJSON(engine: engine, path: "/api/charlooks/presets")) ?? [:]
                }
            case .garage:
                if force || garageData.isEmpty {
                    garageData = try await api.getJSON(engine: engine, path: "/api/garage", query: q)
                }
                if garageModsData.isEmpty {
                    garageModsData = (try? await api.getJSON(engine: engine, path: "/api/garage/mods")) ?? [:]
                }
            case .completion:
                if force || completionData.isEmpty {
                    completionData = try await api.getJSON(engine: engine, path: "/api/completion", query: q)
                }
            case .trophies:
                if force || trophiesData.isEmpty {
                    trophiesData = try await api.getJSON(engine: engine, path: "/api/trophies", query: q)
                }
            case .missions:
                if force || missionsData.isEmpty {
                    missionsData = try await api.getJSON(engine: engine, path: "/api/missions", query: q)
                }
            case .allStats:
                if force || allStatsData.isEmpty {
                    allStatsData = try await api.getJSON(engine: engine, path: "/api/stats", query: q)
                }
            case .saveData:
                if force || saveDataSections.isEmpty {
                    let res = try await api.getJSON(engine: engine, path: "/api/savedata", query: q)
                    saveDataSections = res.dictArray("sections")
                }
            case .fix:
                if force || slotDetail.isEmpty {
                    slotDetail = try await api.getJSON(engine: engine, path: "/api/slot", query: q)
                }
                if force || garageData.isEmpty {
                    garageData = (try? await api.getJSON(engine: engine, path: "/api/garage", query: q)) ?? [:]
                }
                await loadXboxBackups(engine: engine)
            }
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    // MARK: - Open Local Save File

    func openLocalSave(name: String, data: Data, engine: EngineController) async {
        guard engine.phase == .ready else {
            errorBanner = "The Save Garage engine is still starting."
            return
        }
        isBusy = true
        busyMessage = "Opening \(name)..."
        errorBanner = nil
        statusBanner = nil
        defer { isBusy = false; busyMessage = "" }

        do {
            // Check if this is an Xbox ASAV save first
            if let inspect = try? await api.postRaw(engine: engine, path: "/api/xbox/inspect", data: data),
               inspect.str("kind") == "asav" || inspect.boolVal("isAsav") {
                busyMessage = "Decoding Xbox save..."
                let imported = try await api.postRaw(
                    engine: engine,
                    path: "/api/xbox/import",
                    data: data,
                    query: [URLQueryItem(name: "name", value: name)]
                )
                if imported.dict("slots").isEmpty {
                    let (jsav, _) = try await api.getRaw(engine: engine, path: "/api/xbox/jsav")
                    let state = try await api.postRaw(
                        engine: engine,
                        path: "/api/local-open",
                        data: jsav,
                        query: [URLQueryItem(name: "name", value: name)]
                    )
                    applyState(state)
                } else {
                    await refreshState(engine: engine)
                }
            } else {
                let state = try await api.postRaw(
                    engine: engine,
                    path: "/api/local-open",
                    data: data,
                    query: [URLQueryItem(name: "name", value: name)]
                )
                applyState(state)
            }
            drafts = SaveDrafts()
            clearSlotCaches()
            await loadCoreSlotData(engine: engine)
            await loadSectionData(activeSection, engine: engine, force: true)
            statusBanner = "Opened \(name)"
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    // MARK: - Save Edits / Restore / Export


    /// After a save, the engine keeps the original slot bytes and records the edits in `applied`.
    /// The next save is applied to that original again, so drafts must keep the original `value`
    /// and the saved `newValue`. Clearing drafts would drop earlier edits, and using the edited
    /// amount as `value` is what produced save_stale_item.
    func reseedDraftsFromApplied() {
        drafts = SaveDrafts()
        guard let applied = activeSlot?.dict("applied"), !applied.isEmpty else { return }
        for change in applied.dictArray("money") {
            let key = "\(change.intVal("inv")):\(change.intVal("idx"))"
            drafts.money[key] = change
        }
        for change in applied.dictArray("ammo") {
            let key = "\(change.intVal("inv")):\(change.intVal("idx")):\(change.str("type"))"
            drafts.ammo[key] = change
        }
        for change in applied.dictArray("stats") {
            let key = "\(change.str("group")):\(change.intVal("row"))"
            drafts.stats[key] = change
        }
    }

    func appliedMoney(_ item: [String: Any]) -> [String: Any]? {
        activeSlot?.dict("applied").dictArray("money").first {
            $0.intVal("inv") == item.intVal("inv") && $0.intVal("idx") == item.intVal("idx")
        }
    }

    func appliedAmmo(_ row: [String: Any]) -> [String: Any]? {
        activeSlot?.dict("applied").dictArray("ammo").first {
            $0.intVal("inv") == row.intVal("inv") && $0.intVal("idx") == row.intVal("idx")
        }
    }

    func appliedStat(group: String, row: Int) -> [String: Any]? {
        activeSlot?.dict("applied").dictArray("stats").first {
            $0.str("group") == group && $0.intVal("row") == row
        }
    }

    func saveEdits(engine: EngineController) async -> Bool {
        guard let file = activeSlot?.str("file"), !file.isEmpty else {
            errorBanner = "No save is currently open."
            return false
        }
        guard !drafts.isEmpty else {
            statusBanner = "No unsaved edits to apply."
            return true
        }
        isBusy = true
        busyMessage = "Saving edits..."
        errorBanner = nil
        statusBanner = nil
        defer { isBusy = false; busyMessage = "" }

        do {
            let payload = drafts.toPatchPayload(slot: file, selectionId: selectionId, applied: activeSlot?.dict("applied") ?? [:])
            _ = try await api.postJSON(engine: engine, path: "/api/patch", body: payload)
            let state = try await api.waitForJob(engine: engine) { [weak self] stage in
                self?.busyMessage = stage
            }
            applyState(state)
            drafts = SaveDrafts()
            clearSlotCaches()
            await loadCoreSlotData(engine: engine)
            await loadSectionData(activeSection, engine: engine, force: true)
            statusBanner = xboxEditorActive
                ? "Edits saved! Tap Send to Xbox to push to Xbox Cloud."
                : "Edits saved to your local copy."
            return true
        } catch {
            errorBanner = error.localizedDescription
            return false
        }
    }

    func restoreOriginal(engine: EngineController) async {
        guard let file = activeSlot?.str("file"), !file.isEmpty else { return }
        isBusy = true
        busyMessage = "Restoring original save..."
        errorBanner = nil
        statusBanner = nil
        defer { isBusy = false; busyMessage = "" }

        do {
            _ = try await api.postJSON(engine: engine, path: "/api/restore", body: [
                "slot": file,
                "selectionId": selectionId
            ])
            let state = try await api.waitForJob(engine: engine) { [weak self] stage in
                self?.busyMessage = stage
            }
            applyState(state)
            drafts = SaveDrafts()
            clearSlotCaches()
            await loadCoreSlotData(engine: engine)
            await loadSectionData(activeSection, engine: engine, force: true)
            statusBanner = "Restored original save."
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    func exportActiveSave(engine: EngineController) async -> URL? {
        guard let file = activeSlot?.str("file"), !file.isEmpty else { return nil }
        isBusy = true
        busyMessage = "Preparing export..."
        errorBanner = nil
        defer { isBusy = false; busyMessage = "" }

        do {
            let (data, suggested) = try await api.getRaw(
                engine: engine,
                path: "/api/local-file",
                query: [URLQueryItem(name: "file", value: file)]
            )
            let innerName = activeSlot?.str("inner", default: file) ?? file
            let name = suggested ?? "\(innerName).sav"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            errorBanner = error.localizedDescription
            return nil
        }
    }

    // MARK: - Native Xbox Cloud Operations

    func xboxConnectAndDownload(engine: EngineController) async {
        guard engine.phase == .ready else {
            errorBanner = "The Save Garage engine is still starting."
            return
        }
        isBusy = true
        busyMessage = "Connecting to Xbox Cloud..."
        errorBanner = nil
        statusBanner = nil
        defer { isBusy = false; busyMessage = "" }

        do {
            var state = try await api.getJSON(engine: engine, path: "/api/state")
            applyState(state)

            if !xboxConnected {
                busyMessage = "Signing in to Xbox Live..."
                _ = try await api.postJSON(engine: engine, path: "/api/xbox-cloud/signin")
                state = try await api.waitForJob(engine: engine) { [weak self] stage in
                    self?.busyMessage = stage
                }
                applyState(state)
            }

            xboxNeedsTitleChoice = false

            // Sign-in lists the account's titles but does not connect cloud storage.
            // Download requires that connection, which /api/xbox-cloud/confirm makes.
            // Save Garage only offers Grand Theft Auto VI, so pick it automatically.
            if !xboxConnected {
                if let titleId = Self.gtaVITitleId(in: xboxGames) {
                    busyMessage = "Connecting to Grand Theft Auto VI..."
                    _ = try await api.postJSON(engine: engine, path: "/api/xbox-cloud/confirm", body: ["titleId": titleId])
                    state = try await api.waitForJob(engine: engine) { [weak self] stage in
                        self?.busyMessage = stage
                    }
                    applyState(state)
                } else if xboxGames.count > 1 {
                    xboxNeedsTitleChoice = true
                    statusBanner = "Several Xbox titles were found and none was named Grand Theft Auto VI. Choose the game below."
                    return
                } else {
                    throw EngineError.message("Grand Theft Auto VI was not found on this Xbox account.")
                }
            }

            if !xboxConnected {
                throw EngineError.message("Could not connect to Grand Theft Auto VI on Xbox Cloud.")
            }

            busyMessage = "Downloading Xbox Cloud saves..."
            _ = try await api.postJSON(engine: engine, path: "/api/xbox-cloud/download")
            state = try await api.waitForJob(engine: engine) { [weak self] stage in
                self?.busyMessage = stage
            }
            applyState(state)

            let count = xboxSaves.count
            if count == 0 {
                statusBanner = "Connected to Xbox Cloud, but no GTA VI story saves were found."
            } else {
                statusBanner = count == 1
                    ? "Downloaded 1 GTA VI save from Xbox Cloud."
                    : "Downloaded \(count) GTA VI saves from Xbox Cloud."
            }
        } catch {
            errorBanner = error.localizedDescription
        }
    }


    /// Save Garage's GTA VI title ID (engine/xbox_cloud/common.py GTA6_TITLE_ID).
    static let gtaVITitleID = "2035456122"

    /// Pick Grand Theft Auto VI from the titles sign-in returned.
    /// Games are public as {id, name, inHistory}. Also accept titleId if a future payload uses that key.
    static func gtaVITitleId(in games: [[String: Any]]) -> String? {
        func titleId(_ game: [String: Any]) -> String {
            let id = game.str("id")
            if !id.isEmpty { return id }
            return game.str("titleId", default: game.str("title_id"))
        }
        func titleName(_ game: [String: Any]) -> String {
            game.str("name").lowercased().replacingOccurrences(of: " ", with: "")
        }
        if let match = games.first(where: { titleId($0) == gtaVITitleID }) {
            return titleId(match)
        }
        if let match = games.first(where: {
            let name = titleName($0)
            return name.contains("grandtheftautovi") || name.contains("gtavi") || name == "gta6"
        }) {
            let id = titleId(match)
            return id.isEmpty ? nil : id
        }
        if games.count == 1 {
            let id = titleId(games[0])
            return id.isEmpty ? nil : id
        }
        return nil
    }

    func xboxConfirmTitle(_ titleId: String, engine: EngineController) async {
        isBusy = true
        busyMessage = "Confirming GTA VI title..."
        errorBanner = nil
        defer { isBusy = false; busyMessage = "" }

        do {
            _ = try await api.postJSON(engine: engine, path: "/api/xbox-cloud/confirm", body: ["titleId": titleId])
            let state = try await api.waitForJob(engine: engine) { [weak self] stage in
                self?.busyMessage = stage
            }
            applyState(state)
            xboxNeedsTitleChoice = false
            await xboxDownloadOnly(engine: engine)
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    private func xboxDownloadOnly(engine: EngineController) async {
        busyMessage = "Downloading Xbox Cloud saves..."
        do {
            _ = try await api.postJSON(engine: engine, path: "/api/xbox-cloud/download")
            let state = try await api.waitForJob(engine: engine) { [weak self] stage in
                self?.busyMessage = stage
            }
            applyState(state)
            statusBanner = "Downloaded \(xboxSaves.count) GTA VI saves from Xbox Cloud."
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    func xboxOpenSaveInEditor(slotName: String?, engine: EngineController) async -> Bool {
        guard engine.phase == .ready else { return false }
        isBusy = true
        busyMessage = "Opening save in native editor..."
        errorBanner = nil
        statusBanner = nil
        defer { isBusy = false; busyMessage = "" }

        do {
            if !xboxEditorActive {
                busyMessage = "Fetching keys & decrypting saves..."
                _ = try await api.postJSON(engine: engine, path: "/api/xbox-cloud/editor", body: ["fetchKeys": true])
                let state = try await api.waitForJob(engine: engine) { [weak self] stage in
                    self?.busyMessage = stage
                }
                applyState(state)
            }
            if let slotName, !slotName.isEmpty {
                let expected = "sdimg_SAVEDATA\(slotName)"
                if let match = slots.first(where: { $0.str("file") == expected || $0.str("inner") == slotName }) {
                    activeSlotFile = match.str("file")
                }
            }
            drafts = SaveDrafts()
            clearSlotCaches()
            await loadCoreSlotData(engine: engine)
            await loadSectionData(activeSection, engine: engine, force: true)
            return true
        } catch {
            errorBanner = error.localizedDescription
            return false
        }
    }

    func xboxSendToCloud(engine: EngineController) async {
        guard engine.phase == .ready else { return }
        // Auto-save pending drafts first if any
        if !drafts.isEmpty {
            let saved = await saveEdits(engine: engine)
            if !saved { return }
        }
        isBusy = true
        busyMessage = "Uploading edited save to Xbox Cloud..."
        errorBanner = nil
        statusBanner = nil
        defer { isBusy = false; busyMessage = "" }

        do {
            _ = try await api.postJSON(engine: engine, path: "/api/xbox-cloud/upload", body: ["confirmed": true])
            let state = try await api.waitForJob(engine: engine) { [weak self] stage in
                self?.busyMessage = stage
            }
            applyState(state)
            statusBanner = "Sent to Xbox Cloud! A backup stays safely on your iPhone."
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    func xboxRestoreBackup(engine: EngineController) async {
        guard engine.phase == .ready else { return }
        isBusy = true
        busyMessage = "Restoring backup to Xbox Cloud..."
        errorBanner = nil
        statusBanner = nil
        defer { isBusy = false; busyMessage = "" }

        do {
            _ = try await api.postJSON(engine: engine, path: "/api/xbox-cloud/restore", body: ["confirmed": true])
            let state = try await api.waitForJob(engine: engine) { [weak self] stage in
                self?.busyMessage = stage
            }
            applyState(state)
            statusBanner = "Restored backup to Xbox Cloud."
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    func loadXboxBackups(engine: EngineController) async {
        guard engine.phase == .ready else { return }
        if let res = try? await api.postJSON(engine: engine, path: "/api/xbox-cloud/backups") {
            xboxBackups = res.dictArray("backups")
        }
    }
}
