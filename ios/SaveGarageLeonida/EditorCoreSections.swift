import SwiftUI

// MARK: - 1. Overview Section

struct OverviewSectionView: View {
    @EnvironmentObject private var store: EditorStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let slot = store.activeSlot {
                GlassPanel {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Save Overview", systemImage: "gauge.with.dots.needle.67percent")
                                .font(.headline)
                                .foregroundStyle(LeonidaPalette.shell)
                            Spacer()
                            let bytes = slot.intVal("size")
                            if bytes > 0 {
                                Text(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file))
                                    .font(.caption.monospaced())
                                    .foregroundStyle(LeonidaPalette.smoke)
                            }
                        }

                        let items = slot.dictArray("items")
                        let bankTotal = items.filter { $0.str("kind") == "bank" || $0.str("kind") == "family" }
                            .reduce(0) { $0 + $1.intVal("value") }
                        let luciaCash = items.filter { $0.intVal("inv") == 0 && $0.str("kind") == "cash" }
                            .reduce(0) { $0 + $1.intVal("value") }
                        let jasonCash = items.filter { $0.intVal("inv") == 1 && $0.str("kind") == "cash" }
                            .reduce(0) { $0 + $1.intVal("value") }

                        HStack(spacing: 10) {
                            metricTile(title: "Bank & Family", value: Self.currency(bankTotal), color: LeonidaPalette.cash)
                            metricTile(title: "Lucia Cash", value: Self.currency(luciaCash), color: LeonidaPalette.flamingo)
                            metricTile(title: "Jason Cash", value: Self.currency(jasonCash), color: LeonidaPalette.lagoon)
                        }
                    }
                }
            }

            GlassPanel {
                VStack(alignment: .leading, spacing: 12) {
                    Text("All Editor Sections")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.shell)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(EditorSection.allCases.filter { $0 != .overview }) { sec in
                            Button {
                                store.activeSection = sec
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Image(systemName: sec.icon)
                                        .font(.title3)
                                        .foregroundStyle(LeonidaPalette.magenta)
                                    Text(sec.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(LeonidaPalette.shell)
                                    Text(sec.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(LeonidaPalette.smoke)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(LeonidaPalette.night800.opacity(0.65), in: RoundedRectangle(cornerRadius: 16))
                            }
                        }
                    }
                }
            }
        }
    }

    private func metricTile(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(LeonidaPalette.smoke)
            Text(value)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(LeonidaPalette.night800.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
    }

    static func currency(_ value: Int) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.maximumFractionDigits = 0
        f.currencySymbol = "$"
        return f.string(from: NSNumber(value: value)) ?? "$\(value)"
    }
}

// MARK: - 2. Money Section

struct MoneySectionView: View {
    @EnvironmentObject private var store: EditorStore

    var body: some View {
        let items = store.activeSlot?.dictArray("items") ?? []

        VStack(alignment: .leading, spacing: 14) {
            GlassPanel {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Money & Accounts", systemImage: "dollarsign.circle.fill")
                            .font(.headline)
                            .foregroundStyle(LeonidaPalette.cash)
                        Text("Bank, Family Savings, Lucia & Jason cash, bed stash & BuckMe deposits.")
                            .font(.caption)
                            .foregroundStyle(LeonidaPalette.haze)
                    }
                    Spacer()
                    Button("Max All") {
                        for item in items {
                            let cap = max(item.intVal("max"), item.intVal("value"))
                            setMoney(item: item, value: cap)
                        }
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(LeonidaPalette.night950)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(LeonidaPalette.cash, in: Capsule())
                }
            }

            if items.isEmpty {
                GlassPanel {
                    Text("No money rows found in this save.")
                        .foregroundStyle(LeonidaPalette.haze)
                }
            } else {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    moneyCard(item)
                }
            }
        }
    }

    private func moneyKey(_ item: [String: Any]) -> String {
        "\(item.intVal("inv")):\(item.intVal("idx"))"
    }

    private func currentValue(_ item: [String: Any]) -> Int {
        if let draft = store.drafts.money[moneyKey(item)] {
            // newValue is the amount the player chose. value stays the balance the save had when it was read,
            // which /api/patch checks before writing (a mismatch is save_stale_item).
            if draft["newValue"] != nil {
                return draft.intVal("newValue", default: item.intVal("value"))
            }
            return draft.intVal("value", default: item.intVal("value"))
        }
        if let saved = store.appliedMoney(item) {
            return saved.intVal("newValue", default: item.intVal("value"))
        }
        return item.intVal("value")
    }

    private func setMoney(item: [String: Any], value: Int, stacks: Bool? = nil, repair: Bool? = nil) {
        let key = moneyKey(item)
        let orig = item.intVal("value")
        var entry = store.drafts.money[key] ?? [
            "inv": item.intVal("inv"),
            "idx": item.intVal("idx"),
            "kind": item.str("kind")
        ]
        entry["value"] = orig
        entry["newValue"] = max(0, value)
        if let stacks { entry["stacks"] = stacks }
        if let repair { entry["repair"] = repair }
        let saved = store.appliedMoney(item)
        let savedValue = saved?["newValue"] != nil ? saved?.intVal("newValue") : nil
        if value == orig && entry["stacks"] == nil && entry["repair"] == nil && (savedValue == nil || savedValue == orig) {
            store.drafts.money.removeValue(forKey: key)
        } else {
            store.drafts.money[key] = entry
        }
    }

    private func labelFor(_ item: [String: Any]) -> String {
        let owner = item.intVal("inv") == 0 ? "Lucia" : "Jason"
        switch item.str("kind") {
        case "bank": return "\(owner) · Bank Account"
        case "family": return "Family Savings"
        case "cash": return "\(owner) · Cash on Hand"
        case "stash": return "\(owner) · Bed Stash"
        case "pending": return "\(owner) · BuckMe Pending"
        default: return "\(owner) · \(item.str("kind").capitalized)"
        }
    }

    private func moneyCard(_ item: [String: Any]) -> some View {
        let cap = max(item.intVal("max"), item.intVal("value"), 1)
        let val = currentValue(item)
        let key = moneyKey(item)
        let isEdited = store.drafts.money[key] != nil

        return GlassPanel {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(labelFor(item))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(isEdited ? LeonidaPalette.tangerine : LeonidaPalette.shell)
                    Spacer()
                    Text(OverviewSectionView.currency(val))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(LeonidaPalette.cash)
                }

                Slider(
                    value: Binding(
                        get: { Double(min(val, cap)) },
                        set: { setMoney(item: item, value: Int($0.rounded())) }
                    ),
                    in: 0...Double(cap)
                )
                .tint(LeonidaPalette.cash)

                HStack(spacing: 8) {
                    TextField(
                        "Amount",
                        value: Binding(
                            get: { val },
                            set: { setMoney(item: item, value: min(max(0, $0), cap)) }
                        ),
                        format: .number
                    )
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .font(.subheadline.monospacedDigit())

                    Button("Max") {
                        setMoney(item: item, value: cap)
                    }
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(LeonidaPalette.night800, in: RoundedRectangle(cornerRadius: 8))

                    if isEdited {
                        Button("Reset") {
                            store.drafts.money.removeValue(forKey: key)
                        }
                        .font(.caption)
                        .foregroundStyle(LeonidaPalette.coral)
                    }
                }

                Text("Limit: \(OverviewSectionView.currency(cap))")
                    .font(.caption2)
                    .foregroundStyle(LeonidaPalette.smoke)

                if item.str("kind") == "pending" || item.str("kind") == "bank" {
                    Toggle("Use extra BuckMe / bank stacks", isOn: Binding(
                        get: { store.drafts.money[key]?.boolVal("stacks") ?? false },
                        set: { setMoney(item: item, value: val, stacks: $0) }
                    ))
                    .font(.caption)
                    .tint(LeonidaPalette.magenta)
                }
            }
        }
    }
}

// MARK: - 3. Guns & Ammo Section

struct GunsAmmoSectionView: View {
    @EnvironmentObject private var store: EditorStore
    @State private var selectedChar = "lucia"
    @State private var gunSearch = ""
    @State private var experimentalGuns = true

    var body: some View {
        let invIndex = selectedChar == "lucia" ? 0 : 1
        let ammoRows = store.slotDetail.dictArray("ammo").filter { $0.intVal("inv") == invIndex }
        let gunsInfo = store.slotDetail.dict("guns")
        let charGuns = gunsInfo.dict(selectedChar)
        let availableGuns = charGuns.dictArray("addable").isEmpty ? charGuns.dictArray("available") : charGuns.dictArray("addable")
        let ownedGuns = charGuns.dictArray("owned")
        let missingAmmo = store.slotDetail.dict("missingAmmo").dict(selectedChar).dictArray("missing")

        VStack(alignment: .leading, spacing: 14) {
            Picker("Character", selection: $selectedChar) {
                Text("Lucia").tag("lucia")
                Text("Jason").tag("jason")
            }
            .pickerStyle(.segmented)

            // Armory Quick Unlocks
            GlassPanel {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Armory Unlocks", systemImage: "sparkles")
                        .font(.headline)
                        .foregroundStyle(LeonidaPalette.gold)

                    Toggle("Unlock all weapon finishes (variants)", isOn: Binding(
                        get: { (store.drafts.guns.dict("variants")[selectedChar] as? String) == "all" },
                        set: { on in
                            var v = store.drafts.guns.dict("variants")
                            if on { v[selectedChar] = "all" } else { v.removeValue(forKey: selectedChar) }
                            if v.isEmpty { store.drafts.guns.removeValue(forKey: "variants") } else { store.drafts.guns["variants"] = v }
                        }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.magenta)

                    Toggle("Unlock all extra weapon mods & parts", isOn: Binding(
                        get: { (store.drafts.guns.dict("mods")[selectedChar] as? String) == "all" },
                        set: { on in
                            var m = store.drafts.guns.dict("mods")
                            if on { m[selectedChar] = "all" } else { m.removeValue(forKey: selectedChar) }
                            if m.isEmpty { store.drafts.guns.removeValue(forKey: "mods") } else { store.drafts.guns["mods"] = m }
                        }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.magenta)

                    Toggle("Mark weapons discovered in compendium", isOn: Binding(
                        get: { store.drafts.guns.boolVal("discover") },
                        set: { on in
                            if on { store.drafts.guns["discover"] = true } else { store.drafts.guns.removeValue(forKey: "discover") }
                        }
                    ))
                    .font(.subheadline)
                    .tint(LeonidaPalette.magenta)

                    if !missingAmmo.isEmpty {
                        Button {
                            var ma = store.drafts.missingAmmo
                            ma[selectedChar] = missingAmmo.map { $0.str("type", default: $0.str("id")) }
                            store.drafts.missingAmmo = ma
                        } label: {
                            Label("Add \(missingAmmo.count) Missing Ammo Types (Full Load)", systemImage: "plus.circle.fill")
                        }
                        .buttonStyle(GlassButtonStyle())
                    }
                }
            }

            // Ammo Sliders
            GlassPanel {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("Ammo Reserves", systemImage: "scope")
                            .font(.headline)
                            .foregroundStyle(LeonidaPalette.shell)
                        Spacer()
                        Button("Max All Ammo") {
                            for row in ammoRows {
                                let maxVal = max(row.intVal("max", default: 999), row.intVal("value"))
                                setAmmo(row: row, value: maxVal)
                            }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(LeonidaPalette.night950)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(LeonidaPalette.tangerine, in: Capsule())
                    }

                    if ammoRows.isEmpty {
                        Text("No carried ammo rows found for \(selectedChar.capitalized).")
                            .font(.caption)
                            .foregroundStyle(LeonidaPalette.haze)
                    } else {
                        ForEach(Array(ammoRows.enumerated()), id: \.offset) { _, row in
                            let key = ammoKey(row)
                            let cap = max(row.intVal("max", default: 999), row.intVal("value"), 1)
                            let cur: Int = {
                                if let draft = store.drafts.ammo[key] {
                                    return draft["newValue"] != nil ? draft.intVal("newValue") : draft.intVal("value")
                                }
                                if let saved = store.appliedAmmo(row), saved["newValue"] != nil {
                                    return saved.intVal("newValue")
                                }
                                return row.intVal("value")
                            }()
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(row.str("label", default: row.str("type").capitalized))
                                        .font(.subheadline)
                                        .foregroundStyle(LeonidaPalette.shell)
                                    Spacer()
                                    Text("\(cur) / \(cap)")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(LeonidaPalette.tangerine)
                                }
                                Slider(
                                    value: Binding(
                                        get: { Double(min(cur, cap)) },
                                        set: { setAmmo(row: row, value: Int($0.rounded())) }
                                    ),
                                    in: 0...Double(cap)
                                )
                                .tint(LeonidaPalette.tangerine)
                            }
                        }
                    }
                }
            }

            // Add Guns
            GlassPanel {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Weapons Catalog", systemImage: "shield.lefthalf.filled")
                            .font(.headline)
                            .foregroundStyle(LeonidaPalette.shell)
                        Spacer()
                        Text("\(ownedGuns.count) owned")
                            .font(.caption)
                            .foregroundStyle(LeonidaPalette.smoke)
                    }

                    Toggle("Experimental gun adds (delivered to car trunk)", isOn: $experimentalGuns)
                        .font(.caption)
                        .tint(LeonidaPalette.magenta)

                    TextField("Search weapons...", text: $gunSearch)
                        .textFieldStyle(.roundedBorder)

                    let filtered = availableGuns.filter { g in
                        gunSearch.isEmpty ||
                        g.str("label").localizedCaseInsensitiveContains(gunSearch) ||
                        g.str("name").localizedCaseInsensitiveContains(gunSearch)
                    }

                    if filtered.isEmpty {
                        Text(availableGuns.isEmpty ? "All catalog weapons are already owned or none listed." : "No weapons match '\(gunSearch)'.")
                            .font(.caption)
                            .foregroundStyle(LeonidaPalette.smoke)
                    } else {
                        ForEach(Array(filtered.prefix(60).enumerated()), id: \.offset) { _, gun in
                            let gid = gun.str("name", default: gun.str("id"))
                            let picked = isGunPicked(gid)
                            Button {
                                toggleGun(gid, isExp: gun.boolVal("experimental") || experimentalGuns)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(gun.str("label", default: gid))
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(LeonidaPalette.shell)
                                        Text(gun.str("kind", default: gun.str("type")))
                                            .font(.caption2)
                                            .foregroundStyle(LeonidaPalette.smoke)
                                    }
                                    Spacer()
                                    Image(systemName: picked ? "checkmark.circle.fill" : "plus.circle")
                                        .foregroundStyle(picked ? LeonidaPalette.cash : LeonidaPalette.magenta)
                                }
                                .padding(10)
                                .background(LeonidaPalette.night800.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }
                }
            }
        }
    }

    private func ammoKey(_ row: [String: Any]) -> String {
        "\(row.intVal("inv")):\(row.intVal("idx")):\(row.str("type"))"
    }

    private func setAmmo(row: [String: Any], value: Int) {
        let key = ammoKey(row)
        let savedAmmo = store.appliedAmmo(row)
        let savedAmmoValue = savedAmmo?["newValue"] != nil ? savedAmmo?.intVal("newValue") : nil
        if value == row.intVal("value") && (savedAmmoValue == nil || savedAmmoValue == row.intVal("value")) {
            store.drafts.ammo.removeValue(forKey: key)
        } else {
            store.drafts.ammo[key] = [
                "inv": row.intVal("inv"),
                "idx": row.intVal("idx"),
                "type": row.str("type"),
                "value": row.intVal("value"),
                "newValue": value
            ]
        }
    }

    private func isGunPicked(_ id: String) -> Bool {
        let std = store.drafts.guns.stringArray(selectedChar)
        let exp = store.drafts.guns.dict("experimental").stringArray(selectedChar)
        return std.contains(id) || exp.contains(id)
    }

    private func toggleGun(_ id: String, isExp: Bool) {
        if isExp {
            var exp = store.drafts.guns.dict("experimental")
            var list = exp.stringArray(selectedChar)
            if let i = list.firstIndex(of: id) { list.remove(at: i) } else { list.append(id) }
            if list.isEmpty { exp.removeValue(forKey: selectedChar) } else { exp[selectedChar] = list }
            if exp.isEmpty { store.drafts.guns.removeValue(forKey: "experimental") } else { store.drafts.guns["experimental"] = exp }
        } else {
            var list = store.drafts.guns.stringArray(selectedChar)
            if let i = list.firstIndex(of: id) { list.remove(at: i) } else { list.append(id) }
            if list.isEmpty { store.drafts.guns.removeValue(forKey: selectedChar) } else { store.drafts.guns[selectedChar] = list }
        }
    }
}

// MARK: - 4. Consumables Section

struct ConsumablesSectionView: View {
    @EnvironmentObject private var store: EditorStore
    @State private var selectedChar = "lucia"

    var body: some View {
        let chars = store.slotDetail.dict("consumables").dictArray("characters")
        let charObj = chars.first(where: { $0.str("who") == selectedChar || $0.str("character") == selectedChar }) ?? [:]
        let items = charObj.dictArray("items")

        VStack(alignment: .leading, spacing: 14) {
            Picker("Character", selection: $selectedChar) {
                Text("Lucia").tag("lucia")
                Text("Jason").tag("jason")
            }
            .pickerStyle(.segmented)

            GlassPanel {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Consumables", systemImage: "cross.case.fill")
                            .font(.headline)
                            .foregroundStyle(LeonidaPalette.shell)
                        Text("Fill carried health kits, snacks, drinks & field supplies to max capacity.")
                            .font(.caption)
                            .foregroundStyle(LeonidaPalette.haze)
                    }
                    Spacer()
                    Button("Max All") {
                        let ids = items.filter { $0.str("state") != "full" }.map { $0.str("id", default: $0.str("hash")) }
                        if !ids.isEmpty {
                            store.drafts.consumables[selectedChar] = ids
                        }
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(LeonidaPalette.night950)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(LeonidaPalette.cash, in: Capsule())
                }
            }

            if items.isEmpty {
                GlassPanel {
                    Text("No consumable entries reported for \(selectedChar.capitalized).")
                        .font(.subheadline)
                        .foregroundStyle(LeonidaPalette.haze)
                }
            } else {
                GlassPanel {
                    VStack(spacing: 10) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            let cid = item.str("id", default: item.str("hash"))
                            let picked = store.drafts.consumables.stringArray(selectedChar).contains(cid)
                            let isFull = item.str("state") == "full"
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.str("label", default: item.str("name", default: cid)))
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(LeonidaPalette.shell)
                                    Text("\(item.intVal("value")) / \(item.intVal("max"))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(isFull ? LeonidaPalette.cash : LeonidaPalette.smoke)
                                }
                                Spacer()
                                if isFull {
                                    Text("FULL")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(LeonidaPalette.cash)
                                } else {
                                    Button(picked ? "Queued" : "Max") {
                                        var list = store.drafts.consumables.stringArray(selectedChar)
                                        if let i = list.firstIndex(of: cid) { list.remove(at: i) } else { list.append(cid) }
                                        if list.isEmpty {
                                            store.drafts.consumables.removeValue(forKey: selectedChar)
                                        } else {
                                            store.drafts.consumables[selectedChar] = list
                                        }
                                    }
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(picked ? LeonidaPalette.night950 : LeonidaPalette.shell)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(picked ? LeonidaPalette.cash : LeonidaPalette.night800, in: Capsule())
                                }
                            }
                            .padding(10)
                            .background(LeonidaPalette.night800.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
        }
    }
}
