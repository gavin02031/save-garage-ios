import SwiftUI

// MARK: - 8. Garage Section

struct GarageSectionView: View {
    @EnvironmentObject private var store: EditorStore
    @State private var subTab = "vehicles"
    @State private var modelSearch = ""
    @State private var shareCode = ""

    var body: some View {
        let vehicles = store.garageData.dictArray("vehicles")
        let models = store.garageData.dictArray("models")
        let properties = store.garageData.dictArray("properties")

        VStack(alignment: .leading, spacing: 14) {
            Picker("Garage View", selection: $subTab) {
                Text("Vehicles (\(vehicles.count))").tag("vehicles")
                Text("Add Car").tag("add")
                Text("Properties").tag("properties")
            }
            .pickerStyle(.segmented)

            if subTab == "vehicles" {
                vehiclesSubView(vehicles: vehicles)
            } else if subTab == "add" {
                addVehicleSubView(models: models)
            } else {
                propertiesSubView(properties: properties)
            }
        }
    }

    @ViewBuilder
    private func vehiclesSubView(vehicles: [[String: Any]]) -> some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 10) {
                Label("Garage Tools", systemImage: "wrench.fill")
                    .font(.headline)
                    .foregroundStyle(LeonidaPalette.lagoon)

                Toggle("Remove all vehicle trackers", isOn: Binding(
                    get: { store.drafts.garage.boolVal("tracker") },
                    set: { setGarageFlag("tracker", $0) }
                ))
                .font(.subheadline)
                .tint(LeonidaPalette.magenta)

                Toggle("Clear all red tags (untag all)", isOn: Binding(
                    get: { (store.drafts.garage["untag"] as? String) == "all" },
                    set: { on in
                        if on { store.drafts.garage["untag"] = "all" } else { store.drafts.garage.removeValue(forKey: "untag") }
                    }
                ))
                .font(.subheadline)
                .tint(LeonidaPalette.magenta)
            }
        }

        if vehicles.isEmpty {
            GlassPanel {
                Text("No stored vehicles found in this save.")
                    .font(.subheadline)
                    .foregroundStyle(LeonidaPalette.haze)
            }
        } else {
            ForEach(Array(vehicles.enumerated()), id: \.offset) { _, car in
                vehicleCard(car)
            }
        }
    }

    private func vehicleCard(_ car: [String: Any]) -> some View {
        let key = car.str("key", default: car.str("id"))
        let name = car.str("label", default: car.str("modelName", default: car.str("model", default: "Vehicle")))
        let origPlate = car.str("plate")
        let plateDraft = existingPlate(key: key) ?? origPlate
        let removed = store.drafts.garage.stringArray("remove").contains(key)

        return GlassPanel(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(removed ? LeonidaPalette.coral : LeonidaPalette.shell)
                            .strikethrough(removed)
                        Text(car.str("spotLabel", default: car.str("garage", default: "Stored")))
                            .font(.caption2)
                            .foregroundStyle(LeonidaPalette.smoke)
                    }
                    Spacer()
                    Button(removed ? "Undo Remove" : "Remove") {
                        toggleRemove(key: key)
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(removed ? LeonidaPalette.cash : LeonidaPalette.coral)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(LeonidaPalette.night800, in: Capsule())
                }

                if !removed && !key.isEmpty {
                    HStack(spacing: 8) {
                        Text("Plate")
                            .font(.caption)
                            .foregroundStyle(LeonidaPalette.haze)
                        TextField("Plate", text: Binding(
                            get: { plateDraft },
                            set: { setPlate(key: key, from: origPlate, to: $0.uppercased()) }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                    }

                    HStack(spacing: 8) {
                        quickCarPill("Max Upgrades", active: hasUpgrades(key: key)) {
                            toggleUpgrades(key: key)
                        }
                        quickCarPill("Bulletproof", active: isBulletproof(key: key)) {
                            toggleBulletproof(key: key)
                        }
                        quickCarPill("Repair & Fuel", active: hasCondition(key: key)) {
                            toggleCondition(key: key)
                        }
                    }
                }
            }
        }
    }

    private func quickCarPill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(active ? LeonidaPalette.night950 : LeonidaPalette.shell)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(active ? LeonidaPalette.cash : LeonidaPalette.night800, in: Capsule())
        }
    }

    @ViewBuilder
    private func addVehicleSubView(models: [[String: Any]]) -> some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 10) {
                Label("Import by Share Code", systemImage: "qrcode")
                    .font(.headline)
                    .foregroundStyle(LeonidaPalette.orchid)
                HStack(spacing: 8) {
                    TextField("Paste vehicle share code...", text: $shareCode)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                    Button("Queue") {
                        let trimmed = shareCode.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        var list = store.drafts.garage.dictArray("shared")
                        list.append(["code": trimmed])
                        store.drafts.garage["shared"] = list
                        store.drafts.garage["experimental"] = true
                        shareCode = ""
                        store.statusBanner = "Queued shared vehicle import."
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(LeonidaPalette.night950)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(LeonidaPalette.orchid, in: Capsule())
                }
            }
        }

        GlassPanel {
            VStack(alignment: .leading, spacing: 10) {
                Label("Add Vehicle from Catalog", systemImage: "car.fill")
                    .font(.headline)
                    .foregroundStyle(LeonidaPalette.shell)

                TextField("Search vehicle model...", text: $modelSearch)
                    .textFieldStyle(.roundedBorder)

                let filtered = models.filter { m in
                    modelSearch.isEmpty ||
                    m.str("label").localizedCaseInsensitiveContains(modelSearch) ||
                    m.str("name").localizedCaseInsensitiveContains(modelSearch) ||
                    m.str("class").localizedCaseInsensitiveContains(modelSearch)
                }

                ForEach(Array(filtered.prefix(60).enumerated()), id: \.offset) { _, m in
                    let hash = m.str("hash", default: m.str("id"))
                    Button {
                        var adds = store.drafts.garage.dictArray("add")
                        adds.append(["model": hash, "record": "auto"])
                        store.drafts.garage["add"] = adds
                        store.statusBanner = "Queued \(m.str("label", default: m.str("name"))) to add to garage."
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.str("label", default: m.str("name", default: hash)))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(LeonidaPalette.shell)
                                Text(m.str("class", default: "Vehicle"))
                                    .font(.caption2)
                                    .foregroundStyle(LeonidaPalette.smoke)
                            }
                            Spacer()
                            Image(systemName: "plus.circle.fill")
                                .foregroundStyle(LeonidaPalette.magenta)
                        }
                        .padding(10)
                        .background(LeonidaPalette.night800.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func propertiesSubView(properties: [[String: Any]]) -> some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 10) {
                Label("Properties & Garages", systemImage: "building.2.fill")
                    .font(.headline)
                    .foregroundStyle(LeonidaPalette.gold)

                if properties.isEmpty {
                    Text("No properties listed for this save.")
                        .font(.caption)
                        .foregroundStyle(LeonidaPalette.haze)
                } else {
                    ForEach(Array(properties.enumerated()), id: \.offset) { _, prop in
                        let pid = prop.str("id")
                        let owned = prop.boolVal("owned")
                        let propsDraft = store.drafts.garage.dict("properties")
                        let queuedGive = propsDraft.stringArray("give").contains(pid)

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(prop.str("name", default: pid))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(LeonidaPalette.shell)
                                Text("\(prop.intVal("spots")) spots")
                                    .font(.caption2)
                                    .foregroundStyle(LeonidaPalette.smoke)
                            }
                            Spacer()
                            if owned {
                                Text("OWNED")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(LeonidaPalette.cash)
                            } else {
                                Button(queuedGive ? "Queued" : "Give") {
                                    var p = store.drafts.garage.dict("properties")
                                    var give = p.stringArray("give")
                                    if let i = give.firstIndex(of: pid) { give.remove(at: i) } else { give.append(pid) }
                                    p["give"] = give
                                    store.drafts.garage["properties"] = p
                                }
                                .font(.caption.weight(.bold))
                                .foregroundStyle(queuedGive ? LeonidaPalette.night950 : LeonidaPalette.shell)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(queuedGive ? LeonidaPalette.cash : LeonidaPalette.night800, in: Capsule())
                            }
                        }
                        .padding(10)
                        .background(LeonidaPalette.night800.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
    }

    private func setGarageFlag(_ key: String, _ on: Bool) {
        if on { store.drafts.garage[key] = true } else { store.drafts.garage.removeValue(forKey: key) }
    }

    private func existingPlate(key: String) -> String? {
        store.drafts.garage.dictArray("plates").first(where: { $0.str("key") == key })?.str("to")
    }

    private func setPlate(key: String, from: String, to: String) {
        var plates = store.drafts.garage.dictArray("plates").filter { $0.str("key") != key }
        if to != from {
            plates.append(["key": key, "from": from, "to": to])
        }
        if plates.isEmpty { store.drafts.garage.removeValue(forKey: "plates") } else { store.drafts.garage["plates"] = plates }
    }

    private func hasUpgrades(key: String) -> Bool {
        store.drafts.garage.dictArray("upgrades").contains(where: { $0.str("key") == key })
    }

    private func toggleUpgrades(key: String) {
        var list = store.drafts.garage.dictArray("upgrades")
        if let i = list.firstIndex(where: { $0.str("key") == key }) {
            list.remove(at: i)
        } else {
            list.append(["key": key, "add": ["turbo", "transmission", "nitrous"]])
        }
        if list.isEmpty { store.drafts.garage.removeValue(forKey: "upgrades") } else { store.drafts.garage["upgrades"] = list }
    }

    private func isBulletproof(key: String) -> Bool {
        store.drafts.garage.dictArray("bulletproof").contains(where: { $0.str("key") == key })
    }

    private func toggleBulletproof(key: String) {
        var list = store.drafts.garage.dictArray("bulletproof")
        if let i = list.firstIndex(where: { $0.str("key") == key }) {
            list.remove(at: i)
        } else {
            list.append(["key": key, "on": "stack"])
            store.drafts.garage["experimental"] = true
        }
        if list.isEmpty { store.drafts.garage.removeValue(forKey: "bulletproof") } else { store.drafts.garage["bulletproof"] = list }
    }

    private func hasCondition(key: String) -> Bool {
        store.drafts.garage.dictArray("condition").contains(where: { $0.str("key") == key })
    }

    private func toggleCondition(key: String) {
        var list = store.drafts.garage.dictArray("condition")
        if let i = list.firstIndex(where: { $0.str("key") == key }) {
            list.remove(at: i)
        } else {
            list.append(["key": key, "repair": true, "refuel": true, "clean": true])
            store.drafts.garage["experimental"] = true
        }
        if list.isEmpty { store.drafts.garage.removeValue(forKey: "condition") } else { store.drafts.garage["condition"] = list }
    }

    private func toggleRemove(key: String) {
        var list = store.drafts.garage.stringArray("remove")
        if let i = list.firstIndex(of: key) { list.remove(at: i) } else { list.append(key) }
        if list.isEmpty { store.drafts.garage.removeValue(forKey: "remove") } else { store.drafts.garage["remove"] = list }
    }
}

// MARK: - 9. Featured Stats Section

struct StatsSectionView: View {
    @EnvironmentObject private var store: EditorStore

    var body: some View {
        let featured = store.slotDetail.dictArray("featured")

        VStack(alignment: .leading, spacing: 14) {
            GlassPanel {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Featured Stats", systemImage: "chart.bar.fill")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.lagoon)
                    Text("Edit key character & game progression stats safely.")
                        .font(.caption)
                        .foregroundStyle(LeonidaPalette.haze)
                }
            }

            if featured.isEmpty {
                GlassPanel {
                    Text("No featured stats reported for this save. Check the All Stats tab to browse every stat row.")
                        .font(.subheadline)
                        .foregroundStyle(LeonidaPalette.haze)
                }
            } else {
                ForEach(Array(featured.enumerated()), id: \.offset) { _, feat in
                    GlassPanel(padding: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(feat.str("label", default: feat.str("name")))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(LeonidaPalette.shell)
                            ForEach(Array(feat.dictArray("entries").enumerated()), id: \.offset) { _, entry in
                                let g = entry.str("group")
                                let r = entry.intVal("row")
                                let key = "\(g):\(r)"
                                let cur: Double = {
                                    if let draft = store.drafts.stats[key] {
                                        return draft["newValue"] != nil ? draft.doubleVal("newValue") : draft.doubleVal("value")
                                    }
                                    if let saved = store.appliedStat(group: g, row: r), saved["newValue"] != nil {
                                        return saved.doubleVal("newValue")
                                    }
                                    return entry.doubleVal("value")
                                }()
                                let cap = max(entry.doubleVal("max", default: 100), cur, 1)
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(entry.str("label", default: entry.str("owner", default: "Row \(r)")))
                                            .font(.caption)
                                            .foregroundStyle(LeonidaPalette.haze)
                                        Spacer()
                                        Text(String(format: "%.0f", cur))
                                            .font(.caption.weight(.bold).monospacedDigit())
                                            .foregroundStyle(LeonidaPalette.lagoon)
                                    }
                                    Slider(
                                        value: Binding(
                                            get: { cur },
                                            set: { val in
                                                store.drafts.stats[key] = [
                                                    "group": g,
                                                    "row": r,
                                                    "base": entry.intVal("base"),
                                                    "qual": entry.intVal("qual"),
                                                    "owner": entry.intVal("owner"),
                                                    "value": entry["value"] ?? 0,
                                                    "newValue": Int(val.rounded())
                                                ]
                                            }
                                        ),
                                        in: 0...cap
                                    )
                                    .tint(LeonidaPalette.lagoon)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 10. Completion Section

struct CompletionSectionView: View {
    @EnvironmentObject private var store: EditorStore

    private let parts: [(id: String, title: String)] = [
        ("compendium", "Compendium"),
        ("discovery", "Map Discovery"),
        ("challenges", "Challenges"),
        ("gyms", "Gyms & Memberships"),
        ("activities", "Activities"),
        ("robberies", "Robberies"),
        ("fencing", "Fencing"),
        ("activities2", "Extra Activities"),
        ("hoops", "Hoops"),
        ("vehicles", "Vehicle Compendium"),
        ("collectibles", "Collectibles"),
        ("tasks", "Tasks & Strangers"),
        ("gangs", "Gang Hideouts"),
        ("sidemissions", "Side Missions")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GlassPanel {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("100% Completion & Cheats", systemImage: "checklist.checked")
                            .font(.headline)
                            .foregroundStyle(LeonidaPalette.gold)
                        Text("Check off 100% checklist categories, unlock cheats & award progress.")
                            .font(.caption)
                            .foregroundStyle(LeonidaPalette.haze)
                    }
                    Spacer()
                    Button("All Parts") {
                        for p in parts {
                            store.drafts.completion[p.id] = true
                        }
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(LeonidaPalette.night950)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(LeonidaPalette.gold, in: Capsule())
                }
            }

            GlassPanel {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Cheats & Awards", systemImage: "bolt.fill")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.magenta)

                    Toggle("Unlock all in-game cheats", isOn: Binding(
                        get: { (store.drafts.completion.dict("cheats")["cheats"] as? String) == "all" },
                        set: { on in
                            var c = store.drafts.completion.dict("cheats")
                            if on { c["cheats"] = "all" } else { c.removeValue(forKey: "cheats") }
                            if c.isEmpty { store.drafts.completion.removeValue(forKey: "cheats") } else { store.drafts.completion["cheats"] = c }
                        }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.magenta)

                    Toggle("Unlock cheats before story ending (story flag)", isOn: Binding(
                        get: { store.drafts.completion.dict("cheats").boolVal("story_flag") },
                        set: { on in
                            var c = store.drafts.completion.dict("cheats")
                            if on { c["story_flag"] = true } else { c.removeValue(forKey: "story_flag") }
                            if c.isEmpty { store.drafts.completion.removeValue(forKey: "cheats") } else { store.drafts.completion["cheats"] = c }
                        }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.magenta)

                    Toggle("Complete weapon & progression awards", isOn: Binding(
                        get: { store.drafts.completion["awards"] != nil },
                        set: { on in
                            if on { store.drafts.completion["awards"] = ["all": true] } else { store.drafts.completion.removeValue(forKey: "awards") }
                        }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.magenta)
                }
            }

            GlassPanel {
                VStack(alignment: .leading, spacing: 10) {
                    Text("100% Checklist Parts")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.shell)
                    ForEach(parts, id: \.id) { part in
                        Toggle(part.title, isOn: Binding(
                            get: { store.drafts.completion.boolVal(part.id) },
                            set: { on in
                                if on { store.drafts.completion[part.id] = true } else { store.drafts.completion.removeValue(forKey: part.id) }
                            }
                        ))
                        .font(.subheadline)
                        .tint(LeonidaPalette.gold)
                    }
                }
            }
        }
    }
}

// MARK: - 11. Missions Section

struct MissionsSectionView: View {
    @EnvironmentObject private var store: EditorStore

    var body: some View {
        let chapters = store.missionsData.dictArray("chapters")

        VStack(alignment: .leading, spacing: 14) {
            GlassPanel {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Story Missions", systemImage: "flag.checkered")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.shell)
                    Text("Track completed chapters, missions & gold medals.")
                        .font(.caption)
                        .foregroundStyle(LeonidaPalette.haze)
                }
            }

            if chapters.isEmpty {
                GlassPanel {
                    Text("No mission chapters loaded for this save.")
                        .font(.subheadline)
                        .foregroundStyle(LeonidaPalette.haze)
                }
            } else {
                ForEach(Array(chapters.enumerated()), id: \.offset) { _, ch in
                    GlassPanel(padding: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(ch.str("title", default: "Chapter \(ch.intVal("n"))"))
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(LeonidaPalette.flamingo)
                                Spacer()
                                Text("\(ch.intVal("done")) / \(ch.intVal("of"))")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(LeonidaPalette.cash)
                            }
                            ForEach(Array(ch.dictArray("missions").enumerated()), id: \.offset) { _, m in
                                let done = m.boolVal("done")
                                HStack {
                                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(done ? LeonidaPalette.cash : LeonidaPalette.smoke)
                                    Text(m.str("title", default: m.str("id")))
                                        .font(.caption)
                                        .foregroundStyle(done ? LeonidaPalette.shell : LeonidaPalette.haze)
                                    Spacer()
                                    if !m.str("medal").isEmpty {
                                        Text(m.str("medal").uppercased())
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(LeonidaPalette.gold)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 12. World & Characters Section

struct WorldSectionView: View {
    @EnvironmentObject private var store: EditorStore

    var body: some View {
        let clock = store.worldData.dict("clock")
        let player = store.worldData.dict("player")
        let levels = store.worldData.dict("levels")
        let curHour = store.drafts.world.dict("time")["hour"] != nil
            ? store.drafts.world.dict("time").intVal("hour")
            : clock.intVal("hour", default: 12)
        let curMinute = store.drafts.world.dict("time")["minute"] != nil
            ? store.drafts.world.dict("time").intVal("minute")
            : clock.intVal("minute")
        let curHealth = store.drafts.world["health"] != nil
            ? store.drafts.world.doubleVal("health")
            : store.worldData.doubleVal("health", default: 100)
        let curRel = store.drafts.world["relationship"] != nil
            ? store.drafts.world.doubleVal("relationship")
            : player.doubleVal("relationship", default: 50)

        VStack(alignment: .leading, spacing: 14) {
            // Time, Health & Armour
            GlassPanel {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Clock, Health & Armour", systemImage: "sun.max.fill")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.tangerine)

                    HStack {
                        Text(String(format: "Time of Day: %02d:%02d", curHour, curMinute))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(LeonidaPalette.shell)
                        Spacer()
                        Stepper("Hr", value: Binding(
                            get: { curHour },
                            set: { setClock(hour: ($0 + 24) % 24, minute: curMinute) }
                        ), in: 0...23)
                        .labelsHidden()
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Health")
                                .font(.subheadline)
                                .foregroundStyle(LeonidaPalette.shell)
                            Spacer()
                            Text("\(Int(curHealth)) / 250")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(LeonidaPalette.cash)
                        }
                        Slider(
                            value: Binding(
                                get: { curHealth },
                                set: { store.drafts.world["health"] = Int($0.rounded()) }
                            ),
                            in: 1...250
                        )
                        .tint(LeonidaPalette.cash)
                    }

                    Toggle("Fill Armour to 100%", isOn: Binding(
                        get: { (store.drafts.world["armour"] as? String) == "full" },
                        set: { on in
                            if on { store.drafts.world["armour"] = "full" } else { store.drafts.world.removeValue(forKey: "armour") }
                        }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.lagoon)
                }
            }

            // Lucia & Jason Attributes
            characterWorldCard(who: "lucia", label: "Lucia", color: LeonidaPalette.flamingo, player: player, levels: levels)
            characterWorldCard(who: "jason", label: "Jason", color: LeonidaPalette.lagoon, player: player, levels: levels)

            // Relationship & World Extras
            GlassPanel {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Relationship & World", systemImage: "heart.fill")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.magenta)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Lucia & Jason Relationship")
                                .font(.subheadline)
                                .foregroundStyle(LeonidaPalette.shell)
                            Spacer()
                            Text("\(Int(curRel))")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(LeonidaPalette.magenta)
                        }
                        Slider(
                            value: Binding(
                                get: { curRel },
                                set: { store.drafts.world["relationship"] = Int($0.rounded()) }
                            ),
                            in: 0...100
                        )
                        .tint(LeonidaPalette.magenta)
                    }

                    Toggle("Unlock story-locked relationship", isOn: Binding(
                        get: { store.drafts.world.boolVal("relationshipForce") },
                        set: { on in
                            if on { store.drafts.world["relationshipForce"] = true } else { store.drafts.world.removeValue(forKey: "relationshipForce") }
                        }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.magenta)

                    Toggle("Reveal full Leonida map (clear fog of war)", isOn: Binding(
                        get: { store.drafts.world["fog"] != nil },
                        set: { on in
                            if on { store.drafts.world["fog"] = ["reveal": true] } else { store.drafts.world.removeValue(forKey: "fog") }
                        }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.lagoon)

                    Toggle("Unlock story-gated radio tracks", isOn: Binding(
                        get: { store.drafts.world.dict("radio").boolVal("unlock") },
                        set: { on in
                            if on { store.drafts.world["radio"] = ["unlock": true] } else { store.drafts.world.removeValue(forKey: "radio") }
                        }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.tangerine)

                    Toggle("Mark News app articles read", isOn: Binding(
                        get: { store.drafts.world["news"] != nil },
                        set: { on in
                            if on { store.drafts.world["news"] = ["readAll": true] } else { store.drafts.world.removeValue(forKey: "news") }
                        }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.orchid)
                }
            }
        }
    }

    private func characterWorldCard(who: String, label: String, color: Color, player: [String: Any], levels: [String: Any]) -> some View {
        let pChar = player.dict(who)
        let draftChar = store.drafts.world.dict(who)
        let curSkills = draftChar["skills"] != nil ? draftChar.doubleVal("skills") : pChar.doubleVal("skills", default: 50)
        let curProfile = draftChar["profile"] != nil ? draftChar.doubleVal("profile") : pChar.doubleVal("profile", default: 4)
        let lvlDraft = store.drafts.world.dict("levels").dict(who)
        let lvlChar = levels.dictArray("characters").first(where: { $0.str("key") == who }) ?? [:]
        let lvlNow = lvlChar.dict("levels")

        return GlassPanel {
            VStack(alignment: .leading, spacing: 10) {
                Label("\(label) Attributes & Levels", systemImage: "person.fill")
                    .font(.headline)
                    .foregroundStyle(color)

                Toggle("Special Meter 100%", isOn: Binding(
                    get: { draftChar.boolVal("meter") },
                    set: { setCharWorld(who: who, key: "meter", value: $0 ? true : nil) }
                ))
                .font(.subheadline)
                .tint(color)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("All Skills (raise up to 99)")
                            .font(.caption)
                            .foregroundStyle(LeonidaPalette.haze)
                        Spacer()
                        Text("\(Int(curSkills))")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(color)
                    }
                    Slider(
                        value: Binding(
                            get: { curSkills },
                            set: { setCharWorld(who: who, key: "skills", value: Int($0.rounded())) }
                        ),
                        in: 0...99
                    )
                    .tint(color)
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Criminal Profile (-100 Psycho .. +10 Professional)")
                            .font(.caption)
                            .foregroundStyle(LeonidaPalette.haze)
                        Spacer()
                        Text(String(format: "%.0f", curProfile))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(color)
                    }
                    Slider(
                        value: Binding(
                            get: { curProfile },
                            set: { setCharWorld(who: who, key: "profile", value: Double($0.rounded())) }
                        ),
                        in: -100...10
                    )
                    .tint(color)
                }

                ForEach(["muscle", "cardio", "focus"], id: \.self) { stat in
                    let lvlInfo = lvlNow.dict(stat)
                    let lvlMax = max(lvlInfo.doubleVal("max", default: stat == "muscle" ? 4 : 3), 1)
                    let val = lvlDraft[stat] != nil ? lvlDraft.doubleVal(stat) : lvlInfo.doubleVal("value", default: 0)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(stat.capitalized)
                                .font(.caption)
                                .foregroundStyle(LeonidaPalette.haze)
                            Spacer()
                            Text("\(Int(val))")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(color)
                        }
                        Slider(
                            value: Binding(
                                get: { val },
                                set: { newVal in
                                    var allLvl = store.drafts.world.dict("levels")
                                    var cLvl = allLvl.dict(who)
                                    cLvl[stat] = Int(newVal.rounded())
                                    allLvl[who] = cLvl
                                    store.drafts.world["levels"] = allLvl
                                }
                            ),
                            in: 0...lvlMax
                        )
                        .tint(color)
                    }
                }
            }
        }
    }

    private func setClock(hour: Int, minute: Int) {
        store.drafts.world["time"] = ["hour": hour, "minute": minute]
    }

    private func setCharWorld(who: String, key: String, value: Any?) {
        var c = store.drafts.world.dict(who)
        if let value { c[key] = value } else { c.removeValue(forKey: key) }
        if c.isEmpty { store.drafts.world.removeValue(forKey: who) } else { store.drafts.world[who] = c }
    }
}

// MARK: - 13. Teleport Section

struct TeleportSectionView: View {
    @EnvironmentObject private var engine: EngineController
    @EnvironmentObject private var store: EditorStore
    @State private var xText = ""
    @State private var yText = ""
    @State private var groundNote: String?

    private let landmarks: [(name: String, x: Double, y: Double)] = [
        ("Vice Beach Boardwalk", 1250, -1420),
        ("Downtown Vice City", 240, -680),
        ("Vice City International Airport", -1150, -2450),
        ("Leonida Keys", -640, -3950),
        ("Port Gellhorn", -2420, 680),
        ("Mount Kalaga", 1480, 3260)
    ]

    var body: some View {
        let tele = store.worldData.dict("teleport")
        let pos = tele.dict("position")

        VStack(alignment: .leading, spacing: 14) {
            GlassPanel {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Current Position", systemImage: "mappin.and.ellipse")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.lagoon)
                    Text(String(format: "X: %.1f   Y: %.1f   Z: %.1f", pos.doubleVal("x"), pos.doubleVal("y"), pos.doubleVal("z")))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(LeonidaPalette.shell)
                    if let groundNote {
                        Text(groundNote)
                            .font(.caption)
                            .foregroundStyle(LeonidaPalette.cash)
                    }
                }
            }

            GlassPanel {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Custom Coordinates")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.shell)
                    HStack(spacing: 8) {
                        TextField("X", text: $xText)
                            .keyboardType(.numbersAndPunctuation)
                            .textFieldStyle(.roundedBorder)
                        TextField("Y", text: $yText)
                            .keyboardType(.numbersAndPunctuation)
                            .textFieldStyle(.roundedBorder)
                        Button("Set") {
                            if let x = Double(xText), let y = Double(yText) {
                                Task { await queueTeleport(x: x, y: y, label: "Custom (\(Int(x)), \(Int(y)))") }
                            }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(LeonidaPalette.night950)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(LeonidaPalette.magenta, in: Capsule())
                    }
                }
            }

            GlassPanel {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Leonida Landmarks")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.shell)
                    ForEach(landmarks, id: \.name) { spot in
                        Button {
                            Task { await queueTeleport(x: spot.x, y: spot.y, label: spot.name) }
                        } label: {
                            HStack {
                                Text(spot.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(LeonidaPalette.shell)
                                Spacer()
                                Text("\(Int(spot.x)), \(Int(spot.y))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(LeonidaPalette.smoke)
                            }
                            .padding(10)
                            .background(LeonidaPalette.night800.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
        }
    }

    private func queueTeleport(x: Double, y: Double, label: String) async {
        do {
            let res = try await store.api.getJSON(engine: engine, path: "/api/teleport/ground", query: [
                URLQueryItem(name: "x", value: String(x)),
                URLQueryItem(name: "y", value: String(y)),
                URLQueryItem(name: "level", value: "street")
            ])
            let problem = res.str("problem")
            if !problem.isEmpty {
                store.errorBanner = "Teleport check: \(problem)"
                return
            }
            let z = res.doubleVal("z", default: 25)
            store.drafts.world["teleport"] = ["x": x, "y": y, "z": z]
            groundNote = "Queued teleport to \(label) (Z = \(String(format: "%.1f", z)))"
        } catch {
            store.drafts.world["teleport"] = ["x": x, "y": y]
            groundNote = "Queued teleport to \(label)"
        }
    }
}
