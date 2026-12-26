import SwiftUI
import UIKit

// MARK: - 5. Wardrobe & Gear Section

struct WardrobeSectionView: View {
    @EnvironmentObject private var store: EditorStore
    @State private var selectedChar = "lucia"
    @State private var search = ""
    @State private var selectedCategory = "All"

    var body: some View {
        let catalogItems = store.itemsCatalog.dictArray("items")
        let categories = ["All"] + Array(Set(catalogItems.map { $0.str("category", default: "Gear") })).sorted()
        let ownedSet = Set(store.itemsData.dict(selectedChar).stringArray("owned"))
        let savedOutfits = store.outfitEditorData.dict(selectedChar).dictArray("slots")

        let filtered = catalogItems.filter { item in
            let owner = item.str("owner")
            if !owner.isEmpty && owner != "both" && owner != selectedChar { return false }
            if selectedCategory != "All" && item.str("category", default: "Gear") != selectedCategory { return false }
            if !search.isEmpty {
                let q = search.lowercased()
                return item.str("label").lowercased().contains(q) ||
                       item.str("name").lowercased().contains(q) ||
                       item.str("id").lowercased().contains(q)
            }
            return true
        }

        VStack(alignment: .leading, spacing: 14) {
            Picker("Character", selection: $selectedChar) {
                Text("Lucia").tag("lucia")
                Text("Jason").tag("jason")
            }
            .pickerStyle(.segmented)

            // Saved Outfits Summary
            if !savedOutfits.isEmpty {
                GlassPanel {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Saved Outfit Slots (\(savedOutfits.count))", systemImage: "hanger")
                            .font(.headline)
                            .foregroundStyle(LeonidaPalette.flamingo)
                        ForEach(Array(savedOutfits.prefix(10).enumerated()), id: \.offset) { idx, slot in
                            HStack {
                                Text(slot.str("name", default: "Outfit Slot \(idx + 1)"))
                                    .font(.subheadline)
                                    .foregroundStyle(LeonidaPalette.shell)
                                Spacer()
                                Text("\(slot.dictArray("pieces").count) pieces")
                                    .font(.caption)
                                    .foregroundStyle(LeonidaPalette.smoke)
                            }
                            .padding(8)
                            .background(LeonidaPalette.night800.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }

            // Clothing & Gear Catalog
            GlassPanel {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Wardrobe & Gear Catalog", systemImage: "tshirt.fill")
                            .font(.headline)
                            .foregroundStyle(LeonidaPalette.shell)
                        Spacer()
                        Button("Queue Visible") {
                            for item in filtered.prefix(80) {
                                let iid = item.str("id", default: item.str("hash"))
                                if !iid.isEmpty && !ownedSet.contains(iid) {
                                    let key = "\(selectedChar):\(iid)"
                                    store.drafts.itemsAdd[key] = ["owner": selectedChar, "item": iid]
                                }
                            }
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(LeonidaPalette.night950)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(LeonidaPalette.flamingo, in: Capsule())
                    }

                    TextField("Search clothing, hats, shoes, gear...", text: $search)
                        .textFieldStyle(.roundedBorder)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(categories, id: \.self) { cat in
                                Button(cat) { selectedCategory = cat }
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(selectedCategory == cat ? LeonidaPalette.night950 : LeonidaPalette.shell)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(selectedCategory == cat ? LeonidaPalette.magenta : LeonidaPalette.night800, in: Capsule())
                            }
                        }
                    }

                    if filtered.isEmpty {
                        Text("No wardrobe items match your filter.")
                            .font(.caption)
                            .foregroundStyle(LeonidaPalette.smoke)
                    } else {
                        ForEach(Array(filtered.prefix(80).enumerated()), id: \.offset) { _, item in
                            let iid = item.str("id", default: item.str("hash"))
                            let key = "\(selectedChar):\(iid)"
                            let owned = ownedSet.contains(iid)
                            let queued = store.drafts.itemsAdd[key] != nil

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.str("label", default: item.str("name", default: iid)))
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(LeonidaPalette.shell)
                                    Text(item.str("category", default: "Wardrobe"))
                                        .font(.caption2)
                                        .foregroundStyle(LeonidaPalette.smoke)
                                }
                                Spacer()
                                if owned {
                                    Text("Owned")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(LeonidaPalette.cash)
                                } else {
                                    Button(queued ? "Queued" : "Unlock") {
                                        if queued {
                                            store.drafts.itemsAdd.removeValue(forKey: key)
                                        } else {
                                            store.drafts.itemsAdd[key] = ["owner": selectedChar, "item": iid]
                                        }
                                    }
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(queued ? LeonidaPalette.night950 : LeonidaPalette.shell)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(queued ? LeonidaPalette.cash : LeonidaPalette.night800, in: Capsule())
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

// MARK: - 6. NPC Swap Section

struct NPCSwapSectionView: View {
    @EnvironmentObject private var store: EditorStore
    @State private var selectedChar = "lucia"
    @State private var search = ""
    @State private var includeFace = true
    @State private var includeHair = true
    @State private var includeBody = true
    @State private var includeOutfit = false

    var body: some View {
        let rawPresets = store.charLooksPresets.dictArray(selectedChar)
        let presets = rawPresets.isEmpty ? store.charLooksPresets.dictArray("presets").filter {
            $0.str("who") == selectedChar || $0.str("character") == selectedChar || $0.str("who").isEmpty
        } : rawPresets

        let filtered = presets.filter { p in
            search.isEmpty ||
            p.str("label").localizedCaseInsensitiveContains(search) ||
            p.str("name").localizedCaseInsensitiveContains(search) ||
            p.str("id").localizedCaseInsensitiveContains(search)
        }

        let currentPick = store.drafts.charLooks.dict(selectedChar).str("look")

        VStack(alignment: .leading, spacing: 14) {
            Picker("Character", selection: $selectedChar) {
                Text("Lucia").tag("lucia")
                Text("Jason").tag("jason")
            }
            .pickerStyle(.segmented)

            GlassPanel {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("NPC Swap Parts", systemImage: "person.2.fill")
                            .font(.headline)
                            .foregroundStyle(LeonidaPalette.orchid)
                        Spacer()
                        Button("Restore Own Look") {
                            var cl = store.drafts.charLooks
                            cl[selectedChar] = ["look": "own"]
                            store.drafts.charLooks = cl
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(LeonidaPalette.shell)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(LeonidaPalette.night800, in: Capsule())
                    }

                    HStack(spacing: 8) {
                        partChip("Face", isOn: $includeFace)
                        partChip("Hair", isOn: $includeHair)
                        partChip("Body", isOn: $includeBody)
                        partChip("Outfit", isOn: $includeOutfit)
                    }

                    TextField("Search NPCs (Vicki, Mandy, Sexyy Red, ...)", text: $search)
                        .textFieldStyle(.roundedBorder)
                }
            }

            GlassPanel {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(filtered.count) Character Looks")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(LeonidaPalette.haze)

                    ForEach(Array(filtered.prefix(80).enumerated()), id: \.offset) { _, preset in
                        let pid = preset.str("id", default: preset.str("name"))
                        let picked = currentPick == pid
                        Button {
                            var parts: [String] = []
                            if includeFace { parts.append("face") }
                            if includeHair { parts.append("hair") }
                            if includeBody { parts.append("body") }
                            if includeOutfit { parts.append("outfit") }
                            var cl = store.drafts.charLooks
                            var charDraft = cl.dict(selectedChar)
                            charDraft["look"] = pid
                            charDraft["parts"] = parts
                            cl[selectedChar] = charDraft
                            store.drafts.charLooks = cl
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.str("label", default: preset.str("name", default: pid)))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(LeonidaPalette.shell)
                                    if preset.boolVal("tested") || !preset.dict("playerConfirmed").isEmpty {
                                        Text("Confirmed working")
                                            .font(.caption2)
                                            .foregroundStyle(LeonidaPalette.cash)
                                    }
                                }
                                Spacer()
                                Image(systemName: picked ? "checkmark.circle.fill" : "person.crop.circle.badge.plus")
                                    .foregroundStyle(picked ? LeonidaPalette.cash : LeonidaPalette.orchid)
                            }
                            .padding(10)
                            .background(LeonidaPalette.night800.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
        }
    }

    private func partChip(_ label: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isOn.wrappedValue ? LeonidaPalette.night950 : LeonidaPalette.shell)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isOn.wrappedValue ? LeonidaPalette.orchid : LeonidaPalette.night800, in: Capsule())
        }
    }
}

// MARK: - 7. Body Sliders Section

struct BodySlidersSectionView: View {
    @EnvironmentObject private var store: EditorStore
    @State private var selectedChar = "lucia"
    @State private var bodyCodeInput = ""

    var body: some View {
        let slidersMeta = store.charLooksPresets.dictArray("sliders")
        let charNow = store.charLooksNow.dict(selectedChar)
        let currentSliders = charNow.dict("sliders")
        let draftSliders = store.drafts.charLooks.dict(selectedChar).dict("sliders")

        VStack(alignment: .leading, spacing: 14) {
            Picker("Character", selection: $selectedChar) {
                Text("Lucia").tag("lucia")
                Text("Jason").tag("jason")
            }
            .pickerStyle(.segmented)

            GlassPanel {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Body Sliders", systemImage: "slider.horizontal.3")
                            .font(.headline)
                            .foregroundStyle(LeonidaPalette.flamingo)
                        Spacer()
                        Button("Reset All") {
                            var cl = store.drafts.charLooks
                            var charDraft = cl.dict(selectedChar)
                            charDraft["resetShape"] = true
                            charDraft.removeValue(forKey: "sliders")
                            cl[selectedChar] = charDraft
                            store.drafts.charLooks = cl
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(LeonidaPalette.coral)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(LeonidaPalette.night800, in: Capsule())
                    }

                    Text("Adjust weight, muscle, chest, butt, hips and body proportions for Lucia and Jason.")
                        .font(.caption)
                        .foregroundStyle(LeonidaPalette.haze)

                    // Shareable Body Code copy/paste
                    HStack(spacing: 8) {
                        TextField("Paste body code JSON...", text: $bodyCodeInput)
                            .textFieldStyle(.roundedBorder)
                            .font(.caption.monospaced())
                        Button("Apply") {
                            applyBodyCode()
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(LeonidaPalette.night800, in: RoundedRectangle(cornerRadius: 8))
                        Button("Copy") {
                            copyBodyCode(current: currentSliders, draft: draftSliders)
                        }
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(LeonidaPalette.night800, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            }

            if slidersMeta.isEmpty {
                GlassPanel {
                    Text("Body slider metadata is loading or not available for this save.")
                        .font(.subheadline)
                        .foregroundStyle(LeonidaPalette.haze)
                }
            } else {
                ForEach(Array(slidersMeta.enumerated()), id: \.offset) { _, sl in
                    let sid = sl.str("id")
                    let name = sl.str("name", default: sid)
                    let opts = (sl["opts"] as? [[Any]]) ?? []
                    let amounts = opts.compactMap { arr -> Double? in
                        if let n = arr.first as? NSNumber { return n.doubleValue }
                        if let i = arr.first as? Int { return Double(i) }
                        if let d = arr.first as? Double { return d }
                        return nil
                    }.sorted()
                    let minA = amounts.first ?? 0
                    let maxA = amounts.last ?? 1
                    let picked = draftSliders[sid] ?? currentSliders[sid]
                    let val = sliderAmount(picked, opts: opts, fallback: minA)

                    GlassPanel(padding: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(LeonidaPalette.shell)
                                Spacer()
                                Text("\(val)")
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(draftSliders[sid] != nil ? LeonidaPalette.tangerine : LeonidaPalette.flamingo)
                            }
                            Slider(
                                value: Binding(
                                    get: { Double(val) },
                                    set: { newVal in
                                        let snapped = nearestAmount(newVal, in: amounts)
                                        setSlider(id: sid, value: kitForAmount(snapped, opts: opts) ?? snapped)
                                    }
                                ),
                                in: Double(minA)...Double(max(minA + 1, maxA))
                            )
                            .tint(LeonidaPalette.flamingo)
                        }
                    }
                }
            }
        }
    }

    private func nearestAmount(_ target: Double, in amounts: [Double]) -> Double {
        guard !amounts.isEmpty else { return target }
        return amounts.min(by: { abs($0 - target) < abs($1 - target) }) ?? target
    }

    private func kitForAmount(_ amount: Double, opts: [[Any]]) -> String? {
        for opt in opts {
            let optAmount = (opt.first as? NSNumber)?.doubleValue
            if let optAmount, abs(optAmount - amount) < 0.0001, opt.count > 1, let kit = opt[1] as? String {
                return kit
            }
        }
        return nil
    }

    private func sliderAmount(_ picked: Any?, opts: [[Any]], fallback: Double) -> Double {
        if let kit = picked as? String {
            for opt in opts where opt.count > 1 {
                if (opt[1] as? String) == kit, let amount = (opt.first as? NSNumber)?.doubleValue {
                    return amount
                }
            }
        }
        if let n = picked as? NSNumber { return n.doubleValue }
        return fallback
    }

    private func setSlider(id: String, value: Any) {
        var cl = store.drafts.charLooks
        var charDraft = cl.dict(selectedChar)
        charDraft.removeValue(forKey: "resetShape")
        var sl = charDraft.dict("sliders")
        sl[id] = value
        charDraft["sliders"] = sl
        cl[selectedChar] = charDraft
        store.drafts.charLooks = cl
    }

    private func copyBodyCode(current: [String: Any], draft: [String: Any]) {
        var merged = current
        for (k, v) in draft { merged[k] = v }
        if let data = try? JSONSerialization.data(withJSONObject: merged),
           let str = String(data: data, encoding: .utf8) {
            UIPasteboard.general.string = str
            store.statusBanner = "Copied body code to clipboard."
        }
    }

    private func applyBodyCode() {
        guard let data = bodyCodeInput.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            store.errorBanner = "Invalid body code JSON."
            return
        }
        var cl = store.drafts.charLooks
        var charDraft = cl.dict(selectedChar)
        charDraft["sliders"] = obj
        cl[selectedChar] = charDraft
        store.drafts.charLooks = cl
        store.statusBanner = "Applied body code sliders for \(selectedChar.capitalized)."
    }
}
