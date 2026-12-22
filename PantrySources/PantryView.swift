import SwiftUI
import UIKit

struct PantryView: View {
    @State private var mode = 0
    @State private var chosen: Set<String> = []
    @State private var got: Set<String> = []
    @State private var extra: [Ingredient] = []
    @State private var newItem = ""
    @State private var now = Date()

    private let paper = Color(red: 0.98, green: 0.973, blue: 1.0)
    private let ink = Color(red: 0.17, green: 0.14, blue: 0.25)
    private let lav = Color(red: 0.49, green: 0.36, blue: 0.94)
    private let soft = Color(red: 0.61, green: 0.58, blue: 0.72)

    private var hot: LinearGradient {
        LinearGradient(colors: [Color(red: 0.79, green: 0.72, blue: 1.0), lav],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var picked: [Recipe] {
        PantrySeed.recipes.filter { chosen.contains($0.id) }
    }

    private var list: [(aisle: String, items: [Ingredient])] {
        shoppingList(recipes: picked, extra: extra)
    }

    private var allItems: [Ingredient] { list.flatMap { $0.items } }

    private var ticked: Int { allItems.filter { got.contains($0.id) }.count }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("", selection: $mode) {
                        Text("Recipes").tag(0)
                        Text("List").tag(1)
                        Text("Shop").tag(2)
                    }
                    .pickerStyle(.segmented)

                    if mode == 0 { recipesPage } else { listPage(shop: mode == 2) }
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 28)
            }
        }
        .background(paper.ignoresSafeArea())
        .preferredColorScheme(.light)
        .onAppear { load() }
        .onChange(of: chosen) { save() }
        .onChange(of: got) { save() }
        .onChange(of: extra) { save() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text("PANTRY")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.7)
                    .foregroundStyle(lav)
                Spacer()
                if mode > 0 {
                    Button {
                        copyList()
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(soft)
                            .padding(.trailing, 14)
                    }
                    .buttonStyle(.plain)
                }
            }
            Text(title)
                .font(.system(size: 26, weight: .semibold, design: .serif))
                .foregroundStyle(ink)
            Text(subtitle)
                .font(.system(size: 12.5))
                .foregroundStyle(soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(.ultraThinMaterial)
    }

    private var title: String {
        switch mode {
        case 1: return "The list"
        case 2: return ticked == allItems.count && !allItems.isEmpty ? "That's the shop" : "In the aisle"
        default: return "What's cooking"
        }
    }

    private var subtitle: String {
        switch mode {
        case 1:
            if picked.isEmpty { return "Pick some recipes first." }
            return "\(allItems.count) things, \(picked.count) recipes, one trip."
        case 2:
            if allItems.isEmpty { return "Nothing on it yet." }
            return "\(ticked) of \(allItems.count) in the cart."
        default:
            return picked.isEmpty ? "Tap what you'll eat this fortnight." : "\(picked.count) picked."
        }
    }

    private var recipesPage: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(PantrySeed.recipes) { recipe in
                Button {
                    toggleChoice(recipe)
                } label: {
                    HStack(alignment: .center, spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(chosen.contains(recipe.id) ? AnyShapeStyle(hot) : AnyShapeStyle(Color.clear))
                                .overlay(Circle().stroke(chosen.contains(recipe.id) ? Color.clear : lav.opacity(0.35), lineWidth: 1.5))
                                .frame(width: 22, height: 22)
                            if chosen.contains(recipe.id) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(recipe.name)
                                .font(.system(size: 15))
                                .foregroundStyle(ink)
                            Text(recipe.ingredients.map { $0.name.lowercased() }.joined(separator: ", "))
                                .font(.system(size: 11))
                                .foregroundStyle(soft)
                                .lineLimit(2)
                        }
                        Spacer()
                        Text(recipe.serves == 1 ? "solo" : "\(recipe.serves)")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(soft)
                    }
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if recipe.id != PantrySeed.recipes.last?.id {
                    Divider().overlay(lav.opacity(0.10))
                }
            }
        }
        .padding(.leading, 2)
    }

    private func listPage(shop: Bool) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if shop, !allItems.isEmpty {
                progressBar
            }

            ForEach(list, id: \.aisle) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(group.aisle.uppercased())
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(1.4)
                        .foregroundStyle(lav)

                    ForEach(group.items) { item in
                        Button {
                            toggleGot(item)
                        } label: {
                            HStack(spacing: 10) {
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(got.contains(item.id) ? Color.clear : lav.opacity(0.40), lineWidth: 1.5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(got.contains(item.id) ? AnyShapeStyle(hot) : AnyShapeStyle(Color.clear))
                                    )
                                    .overlay(
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.white)
                                            .opacity(got.contains(item.id) ? 1 : 0)
                                    )
                                    .frame(width: 20, height: 20)

                                Text(item.name)
                                    .font(.system(size: shop ? 16 : 14))
                                    .foregroundStyle(got.contains(item.id) ? soft : ink)
                                    .strikethrough(got.contains(item.id), color: soft)

                                Spacer()

                                Text(item.label)
                                    .font(.system(size: shop ? 14 : 12.5, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(soft)
                            }
                            .padding(.vertical, shop ? 12 : 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !shop {
                addRow
                if !allItems.isEmpty {
                    Button {
                        got.removeAll()
                        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                    } label: {
                        Text("clear the ticks")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(lav)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
            }
        }
    }

    private var progressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(lav.opacity(0.16))
                Capsule()
                    .fill(hot)
                    .frame(width: geo.size.width * Double(ticked) / Double(max(1, allItems.count)))
            }
        }
        .frame(height: 6)
    }

    private var addRow: some View {
        HStack(spacing: 8) {
            TextField("add something you thought of", text: $newItem)
                .font(.system(size: 13))
                .submitLabel(.done)
                .onSubmit { addExtra() }
            Button {
                addExtra()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(lav)
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 10)
        .overlay(Rectangle().fill(lav.opacity(0.14)).frame(height: 1), alignment: .bottom)
    }

    private func addExtra() {
        let name = newItem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        extra.append(Ingredient(name: name, qty: 1, unit: "each", aisle: "Dry goods"))
        newItem = ""
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    private func toggleChoice(_ recipe: Recipe) {
        if chosen.contains(recipe.id) {
            chosen.remove(recipe.id)
        } else {
            chosen.insert(recipe.id)
        }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    private func toggleGot(_ item: Ingredient) {
        if got.contains(item.id) {
            got.remove(item.id)
        } else {
            got.insert(item.id)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func copyList() {
        var out = "Shopping list\n\n"
        for group in list {
            out += group.aisle + "\n"
            for item in group.items { out += "  - " + item.name + "  " + item.label + "\n" }
            out += "\n"
        }
        UIPasteboard.general.string = out
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func load() {
        let d = UserDefaults.standard
        if let v = d.array(forKey: "chosen") as? [String] { chosen = Set(v) }
        if let v = d.array(forKey: "got") as? [String] { got = Set(v) }
        if let data = d.data(forKey: "extra"), let v = try? JSONDecoder().decode([Ingredient].self, from: data) { extra = v }
    }

    private func save() {
        let d = UserDefaults.standard
        d.set(Array(chosen), forKey: "chosen")
        d.set(Array(got), forKey: "got")
        if let data = try? JSONEncoder().encode(extra) { d.set(data, forKey: "extra") }
    }
}
