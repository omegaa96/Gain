import SwiftUI
import UIKit

struct ContentView: View {
    @AppStorage("rotation") private var rotation = 0
    @AppStorage("recovery") private var recovery = "green"
    @AppStorage("minutes") private var minutes = 60

    @ObservedObject private var sync = GainSync.shared

    @State private var ticks: [String: [Int]] = [:]
    @State private var weights: [String: Double] = [:]
    @State private var effort: [String: String] = [:]
    @State private var easyStreak: [String: Int] = [:]

    @State private var restEnd: Date? = nil
    @State private var restTotal: Int = 1
    @State private var showDone = false
    @State private var showSync = false
    @State private var now = Date()

    private let heart = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    private let paper = Color(red: 0.98, green: 0.973, blue: 1.0)
    private let ink = Color(red: 0.17, green: 0.14, blue: 0.25)
    private let lav = Color(red: 0.49, green: 0.36, blue: 0.94)
    private let soft = Color(red: 0.61, green: 0.58, blue: 0.72)

    private var session: Session { Plan.sessions[rotation % Plan.sessions.count] }

    private var visible: [Exercise] {
        var n = minutes == 30 ? 3 : (minutes == 45 ? 4 : 6)
        if recovery == "red" { n = min(n, 3) }
        return Array(session.exercises.prefix(n))
    }

    private var extraRest: Int { recovery == "yellow" ? 30 : (recovery == "red" ? 60 : 0) }

    private func setsFor(_ ex: Exercise, index: Int) -> Int {
        if recovery == "red" { return 1 }
        if recovery == "yellow" && index >= 3 { return max(1, ex.sets - 1) }
        return ex.sets
    }

    private func tickKey(_ ex: Exercise) -> String { "\(Plan.todayKey)|\(session.id)|\(ex.id)" }
    private func liftKey(_ ex: Exercise) -> String { "\(session.id)|\(ex.id)" }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    segmentedRecovery
                    segmentedTime
                    page
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
        }
        .background(paper.ignoresSafeArea())
        .preferredColorScheme(.light)
        .safeAreaInset(edge: .bottom) { footer }
        .overlay { if showDone { donePanel } }
        .sheet(isPresented: $showSync) { SyncSheet(showing: $showSync) }
        .onReceive(heart) { _ in
            now = Date()
            if let end = restEnd, end.timeIntervalSinceNow <= 0 {
                restEnd = nil
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }
        .onAppear {
            load()
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: ticks) { save() }
        .onChange(of: weights) { save() }
        .onChange(of: effort) { save() }
        .onChange(of: easyStreak) { save() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text("NEXT UP")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.7)
                    .foregroundStyle(lav)
                Spacer()
                Button {
                    showSync = true
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(sync.hasToken ? lav : soft.opacity(0.6))
                        .padding(.trailing, 14)
                }
                .buttonStyle(.plain)
                Button {
                    rotation = (rotation + Plan.sessions.count - 1) % Plan.sessions.count
                    restEnd = nil
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                } label: {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(soft)
                }
                .buttonStyle(.plain)
            }
            Text(session.title)
                .font(.system(size: 26, weight: .semibold, design: .serif))
                .foregroundStyle(ink)
            Text(note)
                .font(.system(size: 12.5))
                .foregroundStyle(soft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(.ultraThinMaterial)
    }

    private var note: String {
        switch recovery {
        case "yellow": return "Hold the weight. Thirty extra seconds."
        case "red": return "One set each. Back off today."
        default: return "Push the weight."
        }
    }

    private var segmentedRecovery: some View {
        Picker("Recovery", selection: $recovery) {
            Text("Green").tag("green")
            Text("Yellow").tag("yellow")
            Text("Red").tag("red")
        }
        .pickerStyle(.segmented)
    }

    private var segmentedTime: some View {
        Picker("Time", selection: $minutes) {
            Text("30").tag(30)
            Text("45").tag(45)
            Text("60").tag(60)
        }
        .pickerStyle(.segmented)
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(visible.enumerated()), id: \.element.id) { index, ex in
                exerciseRow(ex, index: index)
                if ex.id != visible.last?.id {
                    Divider().overlay(lav.opacity(0.10))
                }
            }
        }
        .padding(.leading, 14)
        .overlay(alignment: .leading) {
            Rectangle().fill(lav.opacity(0.22)).frame(width: 1.5)
        }
    }

    private func exerciseRow(_ ex: Exercise, index: Int) -> some View {
        let key = tickKey(ex)
        let done = ticks[key] ?? []
        let count = setsFor(ex, index: index)
        let lift = liftKey(ex)
        let hot = LinearGradient(colors: [Color(red: 0.79, green: 0.72, blue: 1.0), lav],
                                 startPoint: .topLeading, endPoint: .bottomTrailing)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(ex.name)
                    .font(.system(size: 14.5))
                    .foregroundStyle(ink)
                Spacer()
                Text("\(count) x \(ex.reps)")
                    .font(.system(size: 11))
                    .foregroundStyle(soft)
                TextField("lb", value: Binding(
                    get: { weights[lift] ?? 0 },
                    set: { weights[lift] = $0 }
                ), format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.system(size: 13))
                .frame(width: 52)
                .foregroundStyle(ink)
            }

            HStack(spacing: 6) {
                ForEach(0..<count, id: \.self) { s in
                    Button {
                        toggle(key, s, rest: ex.rest + extraRest)
                    } label: {
                        RoundedRectangle(cornerRadius: 7)
                            .fill(done.contains(s) ? AnyShapeStyle(hot) : AnyShapeStyle(Color.clear))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7)
                                    .stroke(done.contains(s) ? Color.clear : lav.opacity(0.40), lineWidth: 1.5)
                            )
                            .overlay(
                                Text(done.contains(s) ? "done" : "")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.white)
                            )
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                ForEach(["easy", "good", "hard"], id: \.self) { word in
                    Button {
                        mark(word, lift)
                    } label: {
                        Text(word)
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 9)
                            .frame(height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 9)
                                    .fill(effort[lift] == word ? AnyShapeStyle(hot) : AnyShapeStyle(Color.clear))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .stroke(effort[lift] == word ? Color.clear : lav.opacity(0.24), lineWidth: 1)
                            )
                            .foregroundStyle(effort[lift] == word ? .white : soft)
                    }
                    .buttonStyle(.plain)
                }
            }

            if (easyStreak[lift] ?? 0) >= 2 {
                Text(ex.bar ? "easy twice, add five pounds." : "easy twice, up one notch.")
                    .font(.system(size: 11).italic())
                    .foregroundStyle(lav)
            }
        }
        .padding(.vertical, 9)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            HStack(spacing: 11) {
                Text(restLabel)
                    .font(.system(size: 15, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(lav)
                    .frame(minWidth: 46, alignment: .leading)

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(lav.opacity(0.16))
                        Capsule()
                            .fill(LinearGradient(colors: [Color(red: 0.79, green: 0.72, blue: 1.0), lav],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * progress)
                    }
                }
                .frame(height: 4)
            }

            Button {
                finish()
            } label: {
                Text("Finished")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(LinearGradient(colors: [Color(red: 0.71, green: 0.61, blue: 1.0), lav],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .background(.ultraThinMaterial)
    }

    private var restLabel: String {
        guard let end = restEnd else { return "rest" }
        let remaining = max(0, Int(end.timeIntervalSince(now).rounded()))
        return String(format: "%d:%02d", remaining / 60, remaining % 60)
    }

    private var progress: Double {
        guard let end = restEnd else { return 0 }
        let remaining = max(0, end.timeIntervalSince(now))
        let total = Double(restTotal)
        if total <= 0 { return 0 }
        return min(1, max(0, 1 - remaining / total))
    }

    private var donePanel: some View {
        ZStack {
            paper.ignoresSafeArea()
            VStack(spacing: 10) {
                Text("SESSION DONE")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.7)
                    .foregroundStyle(lav)
                Text("That's it.")
                    .font(.system(size: 30, weight: .semibold, design: .serif))
                    .foregroundStyle(ink)
                Text("Next session is " + Plan.sessions[rotation % Plan.sessions.count].title + ". Sync: " + sync.status + ". Tap anywhere to close.")
                    .font(.system(size: 14))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(soft)
                    .padding(.top, 4)
            }
            .padding(30)
        }
        .onTapGesture { showDone = false }
    }

    private func toggle(_ key: String, _ setIndex: Int, rest: Int) {
        var list = ticks[key] ?? []
        if list.contains(setIndex) {
            list.removeAll { $0 == setIndex }
        } else {
            list.append(setIndex)
            restTotal = rest
            restEnd = Date().addingTimeInterval(Double(rest))
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        ticks[key] = list
    }

    private func mark(_ word: String, _ lift: String) {
        if effort[lift] == word {
            effort[lift] = ""
            easyStreak[lift] = 0
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            return
        }
        if word == "easy" {
            easyStreak[lift] = (effort[lift] == "easy" ? (easyStreak[lift] ?? 1) + 1 : 1)
        } else {
            easyStreak[lift] = 0
        }
        effort[lift] = word
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    private func finish() {
        let log = SessionLog(
            date: Plan.todayKey,
            session: session.title,
            minutes: minutes,
            recovery: recovery,
            finishedAt: ISO8601DateFormatter().string(from: Date()),
            sets: visible.enumerated().map { index, ex in
                SetLog(
                    exercise: ex.name,
                    sets: (ticks[tickKey(ex)] ?? []).count,
                    planned: setsFor(ex, index: index),
                    weight: weights[liftKey(ex)],
                    effort: effort[liftKey(ex)]
                )
            }
        )
        Task { await sync.push(log) }

        rotation = (rotation + 1) % Plan.sessions.count
        restEnd = nil
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        showDone = true
    }

    private func load() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: "ticks"), let v = try? JSONDecoder().decode([String: [Int]].self, from: data) { ticks = v }
        if let data = d.data(forKey: "weights"), let v = try? JSONDecoder().decode([String: Double].self, from: data) { weights = v }
        if let data = d.data(forKey: "effort"), let v = try? JSONDecoder().decode([String: String].self, from: data) { effort = v }
        if let data = d.data(forKey: "easyStreak"), let v = try? JSONDecoder().decode([String: Int].self, from: data) { easyStreak = v }
    }

    private func save() {
        let d = UserDefaults.standard
        if let data = try? JSONEncoder().encode(ticks) { d.set(data, forKey: "ticks") }
        if let data = try? JSONEncoder().encode(weights) { d.set(data, forKey: "weights") }
        if let data = try? JSONEncoder().encode(effort) { d.set(data, forKey: "effort") }
        if let data = try? JSONEncoder().encode(easyStreak) { d.set(data, forKey: "easyStreak") }
    }
}
