import SwiftUI

struct ContentView: View {
    var body: some View {
        ZStack {
            Color(red: 0.98, green: 0.973, blue: 1.0).ignoresSafeArea()

            VStack(alignment: .leading, spacing: 8) {
                Text("NEXT UP")
                    .font(.system(size: 11, weight: .bold))
                    .tracking(1.6)
                    .foregroundStyle(Color(red: 0.49, green: 0.36, blue: 0.94))

                Text("Chest / Back A")
                    .font(.system(size: 30, weight: .semibold, design: .serif))
                    .foregroundStyle(Color(red: 0.17, green: 0.14, blue: 0.25))

                Text("Bench press · 3×6")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)

                Spacer()
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
