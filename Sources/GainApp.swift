import SwiftUI

@main
struct GainApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

/// One app, two rooms. The lifts in the first tab, the kitchen in the second.
///
/// They share a bundle now, which is the whole point: one icon, one certificate,
/// one slot on a free Apple ID instead of two.
struct RootView: View {
    @AppStorage("tab") private var tab = 0

    private let lav = Color(red: 0.49, green: 0.36, blue: 0.94)

    var body: some View {
        TabView(selection: $tab) {
            ContentView()
                .tabItem { Label("Lifts", systemImage: "dumbbell.fill") }
                .tag(0)

            PantryView()
                .tabItem { Label("Pantry", systemImage: "basket.fill") }
                .tag(1)
        }
        .tint(lav)
    }
}
