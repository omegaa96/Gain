import Foundation

/// One line on a recipe, and one line on the shopping list.
struct Ingredient: Codable, Hashable, Identifiable {
    let name: String
    let qty: Double
    let unit: String
    let aisle: String

    var id: String { "\(name)|\(unit)|\(aisle)" }

    /// "300 g", "2 eggs", "1 can", "1.5 tbsp".
    var label: String {
        let n = qty == qty.rounded() ? String(Int(qty)) : String(format: "%.1f", qty)
        return unit == "each" ? "\(n)" : "\(n) \(unit)"
    }
}

struct Recipe: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let serves: Int
    let ingredients: [Ingredient]
    let steps: [String]
}

enum Aisles {
    static let order = ["Meat", "Dairy", "Produce", "Dry goods", "Frozen"]
}

/// His own rotation — the things he actually eats, not a cookbook.
enum PantrySeed {
    static let recipes: [Recipe] = [
        Recipe(id: "omelette", name: "Two omelettes", serves: 1, ingredients: [
            Ingredient(name: "Eggs", qty: 4, unit: "each", aisle: "Dairy"),
            Ingredient(name: "Butter", qty: 1, unit: "tbsp", aisle: "Dairy"),
            Ingredient(name: "Cheese", qty: 30, unit: "g", aisle: "Dairy")
        ], steps: [
            "Four eggs, beaten, in the pan at 250 degrees.",
            "Fold once, cheese inside, off before it browns."
        ]),
        Recipe(id: "shake", name: "The shake", serves: 1, ingredients: [
            Ingredient(name: "Ryse protein", qty: 1, unit: "scoop", aisle: "Dry goods"),
            Ingredient(name: "Whole milk", qty: 210, unit: "ml", aisle: "Dairy"),
            Ingredient(name: "Peanut butter", qty: 1, unit: "tbsp", aisle: "Dry goods"),
            Ingredient(name: "Banana", qty: 0.5, unit: "each", aisle: "Produce"),
            Ingredient(name: "Protein oats", qty: 25, unit: "g", aisle: "Dry goods")
        ], steps: [
            "Milk in first, then powder, banana and oats, peanut butter last.",
            "Blend 30 seconds; when it stalls, shake the cup and go again."
        ]),
        Recipe(id: "salmon", name: "Sheet-pan salmon", serves: 1, ingredients: [
            Ingredient(name: "Salmon", qty: 200, unit: "g", aisle: "Meat"),
            Ingredient(name: "Rice", qty: 100, unit: "g", aisle: "Dry goods"),
            Ingredient(name: "Broccoli", qty: 150, unit: "g", aisle: "Produce"),
            Ingredient(name: "Lemon", qty: 1, unit: "each", aisle: "Produce"),
            Ingredient(name: "Olive oil", qty: 1, unit: "tbsp", aisle: "Dry goods")
        ], steps: [
            "Rice on first, it takes longest.",
            "Salmon and broccoli on the sheet, lemon over, until the fish flakes."
        ]),
        Recipe(id: "chicken", name: "Chicken and rice", serves: 1, ingredients: [
            Ingredient(name: "Chicken thighs", qty: 250, unit: "g", aisle: "Meat"),
            Ingredient(name: "Rice", qty: 120, unit: "g", aisle: "Dry goods"),
            Ingredient(name: "Broccoli", qty: 150, unit: "g", aisle: "Produce"),
            Ingredient(name: "Olive oil", qty: 1, unit: "tbsp", aisle: "Dry goods")
        ], steps: [
            "Thighs in a hot pan, skin down, don't move them.",
            "Rice and broccoli alongside; salt at the end."
        ]),
        Recipe(id: "chili", name: "Beef chili", serves: 2, ingredients: [
            Ingredient(name: "Ground beef", qty: 300, unit: "g", aisle: "Meat"),
            Ingredient(name: "Kidney beans", qty: 1, unit: "can", aisle: "Dry goods"),
            Ingredient(name: "Onion", qty: 1, unit: "each", aisle: "Produce"),
            Ingredient(name: "Crushed tomato", qty: 1, unit: "can", aisle: "Dry goods"),
            Ingredient(name: "Chili powder", qty: 1, unit: "tbsp", aisle: "Dry goods")
        ], steps: [
            "Onion down first, then the beef until it's brown.",
            "Beans, tomato, chili powder, lid on, twenty minutes."
        ]),
        Recipe(id: "tacos", name: "Tilapia tacos", serves: 1, ingredients: [
            Ingredient(name: "Tilapia", qty: 200, unit: "g", aisle: "Meat"),
            Ingredient(name: "Tortillas", qty: 4, unit: "each", aisle: "Dry goods"),
            Ingredient(name: "Cabbage", qty: 100, unit: "g", aisle: "Produce"),
            Ingredient(name: "Lime", qty: 1, unit: "each", aisle: "Produce")
        ], steps: [
            "Fish in the pan, two minutes a side, break it up.",
            "Cabbage raw on top, lime squeezed over the whole thing."
        ]),
        Recipe(id: "shrimp", name: "Shrimp pasta", serves: 1, ingredients: [
            Ingredient(name: "Shrimp", qty: 200, unit: "g", aisle: "Meat"),
            Ingredient(name: "Pasta", qty: 120, unit: "g", aisle: "Dry goods"),
            Ingredient(name: "Garlic", qty: 2, unit: "clove", aisle: "Produce"),
            Ingredient(name: "Parmesan", qty: 30, unit: "g", aisle: "Dairy"),
            Ingredient(name: "Spinach", qty: 100, unit: "g", aisle: "Produce")
        ], steps: [
            "Pasta on. Garlic in oil, then the shrimp, sixty seconds a side.",
            "Spinach in at the end, parmesan off the heat."
        ]),
        Recipe(id: "oats", name: "Overnight oats", serves: 1, ingredients: [
            Ingredient(name: "Oats", qty: 60, unit: "g", aisle: "Dry goods"),
            Ingredient(name: "Whole milk", qty: 200, unit: "ml", aisle: "Dairy"),
            Ingredient(name: "Honey", qty: 1, unit: "tbsp", aisle: "Dry goods"),
            Ingredient(name: "Peanut butter", qty: 1, unit: "tbsp", aisle: "Dry goods")
        ], steps: [
            "Everything in a jar, stir once, fridge overnight.",
            "Eat it cold; it's better than it sounds."
        ]),
        Recipe(id: "rolls", name: "Pizza rolls", serves: 1, ingredients: [
            Ingredient(name: "Totino's pizza rolls", qty: 1, unit: "bag", aisle: "Frozen")
        ], steps: [
            "Air fryer, 400, eight minutes, don't crowd them."
        ]),
        // Four more, built only from what he already buys, so the kitchen search finds something
        // on a night when the fridge is down to eggs and rice.
        Recipe(id: "beefbowl", name: "Beef and rice bowl", serves: 1, ingredients: [
            Ingredient(name: "Ground beef", qty: 250, unit: "g", aisle: "Meat"),
            Ingredient(name: "Rice", qty: 120, unit: "g", aisle: "Dry goods"),
            Ingredient(name: "Onion", qty: 1, unit: "each", aisle: "Produce"),
            Ingredient(name: "Olive oil", qty: 1, unit: "tbsp", aisle: "Dry goods")
        ], steps: [
            "Beef into a hot pan, break it up, onion in when it's half browned.",
            "Rice under it, salt and pepper, eat it out of the bowl."
        ]),
        Recipe(id: "shrimpbroc", name: "Shrimp and broccoli", serves: 1, ingredients: [
            Ingredient(name: "Shrimp", qty: 200, unit: "g", aisle: "Meat"),
            Ingredient(name: "Broccoli", qty: 150, unit: "g", aisle: "Produce"),
            Ingredient(name: "Rice", qty: 100, unit: "g", aisle: "Dry goods"),
            Ingredient(name: "Garlic", qty: 2, unit: "clove", aisle: "Produce"),
            Ingredient(name: "Olive oil", qty: 1, unit: "tbsp", aisle: "Dry goods")
        ], steps: [
            "Rice on first. Broccoli in the pan with a splash of water, lid on, three minutes.",
            "Garlic, then the shrimp, sixty seconds a side. Over the rice."
        ]),
        Recipe(id: "tilapiarice", name: "Tilapia and rice", serves: 1, ingredients: [
            Ingredient(name: "Tilapia", qty: 200, unit: "g", aisle: "Meat"),
            Ingredient(name: "Rice", qty: 120, unit: "g", aisle: "Dry goods"),
            Ingredient(name: "Butter", qty: 1, unit: "tbsp", aisle: "Dairy"),
            Ingredient(name: "Lemon", qty: 1, unit: "each", aisle: "Produce")
        ], steps: [
            "Fish patted dry, butter in the pan, three minutes a side.",
            "Lemon over both, rice underneath."
        ]),
        Recipe(id: "friedrice", name: "Egg fried rice", serves: 1, ingredients: [
            Ingredient(name: "Eggs", qty: 2, unit: "each", aisle: "Dairy"),
            Ingredient(name: "Rice", qty: 150, unit: "g", aisle: "Dry goods"),
            Ingredient(name: "Butter", qty: 1, unit: "tbsp", aisle: "Dairy"),
            Ingredient(name: "Soy sauce", qty: 1, unit: "tbsp", aisle: "Dry goods")
        ], steps: [
            "Butter hot, eggs straight in, stir them hard until they're just set.",
            "Rice in, soy over, keep it moving for two minutes."
        ])
    ]
}

/// What a fortnight of the chosen recipes adds up to, grouped the way the shop is laid out.
func shoppingList(recipes: [Recipe], extra: [Ingredient]) -> [(aisle: String, items: [Ingredient])] {
    var merged: [String: Ingredient] = [:]
    for ing in recipes.flatMap({ $0.ingredients }) + extra {
        let key = "\(ing.name)|\(ing.unit)"
        if let already = merged[key] {
            merged[key] = Ingredient(name: already.name, qty: already.qty + ing.qty,
                                     unit: already.unit, aisle: already.aisle)
        } else {
            merged[key] = ing
        }
    }
    let all = Array(merged.values)
    return Aisles.order.compactMap { aisle in
        let items = all.filter { $0.aisle == aisle }.sorted { $0.name < $1.name }
        return items.isEmpty ? nil : (aisle, items)
    }
}
