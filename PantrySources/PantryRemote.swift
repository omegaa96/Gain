import Foundation
import Combine

/// Recipes don't live in the build any more. The app reads them from the repo on launch, keeps the
/// last good copy in UserDefaults, and falls back to the built-in seed only if it has never fetched.
/// So a recipe can be changed with a commit, no rebuild, no sideload.
final class RecipeStore: ObservableObject {
    static let remote = URL(string: "https://raw.githubusercontent.com/omegaa96/Gain/main/pantry/recipes.json")!

    @Published private(set) var recipes: [Recipe] = PantrySeed.recipes
    @Published private(set) var updated: Date? = nil

    private let key = "pantry.recipes.v1"

    private struct Payload: Codable {
        var version: Int?
        var updated: String?
        var recipes: [Recipe]
    }

    private struct Cached: Codable {
        var recipes: [Recipe]
        var stamp: Date
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode(Cached.self, from: data),
           !saved.recipes.isEmpty {
            recipes = saved.recipes
            updated = saved.stamp
        }
        refresh()
    }

    /// Pull the current list. Silently keeps what it has if the network or the file is unhappy.
    func refresh() {
        var request = URLRequest(url: RecipeStore.remote)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            guard let self = self, let data = data,
                  let payload = try? JSONDecoder().decode(Payload.self, from: data),
                  !payload.recipes.isEmpty else { return }
            let stamp = Date()
            if let encoded = try? JSONEncoder().encode(Cached(recipes: payload.recipes, stamp: stamp)) {
                UserDefaults.standard.set(encoded, forKey: self.key)
            }
            DispatchQueue.main.async {
                self.recipes = payload.recipes
                self.updated = stamp
            }
        }.resume()
    }
}
