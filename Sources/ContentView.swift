import SwiftUI
import UIKit
import AudioToolbox

struct ContentView: View {
    @AppStorage("rotation") private var rotation = 0
    @AppStorage("recovery") private var recovery = "green"
    @AppStorage("minutes") private var minutes = 60
    @AppStorage("kgMode") private var kgMode = false
    @FocusState private var typing: String?
    @AppStorage("weighIn") private var weighIn = ""
    @State private var showWeigh = false

    @ObservedObject private var sync = GainSync.shared
    @ObservedObject private var heartRate = HeartReader.shared

    @State private var ticks: [String: [Int]] = [:]
    @State private var weights: [String: Double] = [:]
    /// A different number per set, for the days the weight moves between them.
    /// Keyed "lift#set", so his main lift and a stand-in each keep their own.
    @State private var setW: [String: Double] = [:]
    @State private var effort: [String: String] = [:]
    @State private var easyStreak: [String: Int] = [:]
    /// Today's swaps: exercise key -> the stand-in he picked instead.
    @State private var swaps: [String: String] = [:]
    /// The stand-in he's sticking with, by session|exercise. He benches on the Smith machine now,
    /// so a swap should survive the night instead of asking again every session.
    @State private var kept: [String: String] = [:]
    @State private var swapTarget: Exercise? = nil
    /// What actually happened the last time he finished this lift, so the number and
    /// the verdict sit on the row instead of in a log he has to go digging through.
    @State private var lastDone: [String: LastTime] = [:]

    @State private var restEnd: Date? = nil
    @State private var restTotal: Int = 1

    /// The rest timer outlives the screen: the alarm always rang, the countdown used to be gone.
    private func setRest(_ end: Date?) {
        restEnd = end
        UserDefaults.standard.set(end?.timeIntervalSince1970 ?? 0, forKey: "restEndAt")
    }
    @State private var showDone = false
    @State private var showSync = false
    @State private var showLog = false
    @State private var historyRows: [HistorySession] = []
    @State private var logLoading = false
    @State private var now = Date()

    private let heart = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    private let paper = Color(red: 0.98, green: 0.973, blue: 1.0)
    private let ink = Color(red: 0.17, green: 0.14, blue: 0.25)
    private let lav = Color(red: 0.49, green: 0.36, blue: 0.94)
    private let soft = Color(red: 0.61, green: 0.58, blue: 0.72)

    private var hotGrad: LinearGradient {
        LinearGradient(colors: [Color(red: 0.79, green: 0.72, blue: 1.0), lav],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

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

    /// Today's row for this lift. The pick behind it is kept until he switches back.
    private func swapKey(_ ex: Exercise) -> String { "\(Plan.todayKey)|\(session.id)|\(ex.id)" }

    /// Same pair without the date - that is the one he keeps.
    private func keepKey(_ ex: Exercise) -> String { "\(session.id)|\(ex.id)" }

    private func alt(_ ex: Exercise) -> Alt? {
        guard let picked = swaps[swapKey(ex)] else { return nil }
        return ex.alts.first { $0.id == picked }
    }

    /// What the row says: his lift, or the stand-in he swapped to.
    private func shown(_ ex: Exercise) -> String { alt(ex)?.name ?? ex.name }

    private func barbell(_ ex: Exercise) -> Bool { alt(ex)?.bar ?? ex.bar }

    /// Weights live per movement, so a swap keeps its own number and his main lift keeps his.
    private func liftKey(_ ex: Exercise) -> String {
        guard let a = alt(ex) else { return "\(session.id)|\(ex.id)" }
        return "\(session.id)|\(ex.id)|\(a.id)"
    }

    /// A set with nothing typed falls back to the set before it, then to the working weight.
    private func weightFor(_ lift: String, _ setIndex: Int) -> Double {
        if let v = setW["\(lift)#\(setIndex)"] { return v }
        if setIndex > 0, let prev = setW["\(lift)#\(setIndex - 1)"] { return prev }
        return weights[lift] ?? 0
    }

    private func setWeight(_ lift: String, _ setIndex: Int, _ value: Double) {
        setW["\(lift)#\(setIndex)"] = value
        if setIndex == 0 {
            weights[lift] = value
        }
        easyStreak[lift] = 0
    }

    /// The heaviest number on the card - what the plates and the log should follow.
    private func topWeight(_ lift: String) -> Double {
        var best = weights[lift] ?? 0
        for s in 0..<8 {
            if let v = setW["\(lift)#\(s)"], v > best { best = v }
        }
        return best
    }

    private let lbPlates: [Double] = [45, 35, 25, 10, 5, 2.5]
    private let kgPlates: [Double] = [20, 15, 10, 5, 2.5, 1.25]

    /// 20 kg is the bar at his gym; 44 lb is the same bar for the lb side of the switch.
    private var barWeight: Double { kgMode ? 20 : 44 }
    private var unit: String { kgMode ? "kg" : "lb" }
    private var plateSizes: [Double] { kgMode ? kgPlates : lbPlates }

    private func fmt(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.2f", v)
    }

    /// What to hang on each end of the bar, from the weight already typed in.
    private func plateHint(_ lift: String, barbell: Bool) -> String? {
        guard barbell else { return nil }
        let total = topWeight(lift)
        guard total > barWeight + 0.01 else { return nil }
        var rest = (total - barWeight) / 2
        var out: [Double] = []
        for p in plateSizes {
            while rest >= p - 0.01 {
                out.append(p)
                rest -= p
            }
        }
        guard !out.isEmpty else { return nil }
        let shown = out.map(fmt).joined(separator: " + ")
        if rest > 0.05 { return "each side: \(shown)  (\(fmt(rest)) \(unit) short)" }
        return "each side: \(shown) \(unit)"
    }

    /// Three warm-up sets: half, about seventy percent, then a single near the working weight.
    private func warmupHint(_ lift: String, barbell: Bool) -> String? {
        guard barbell else { return nil }
        // The same number the plate maths uses: his heaviest set, not the first row's weight.
        let total = max(topWeight(lift), weights[lift] ?? 0)
        guard total > barWeight + 10 else { return nil }
        let steps: [Double] = [0.5, 0.7, 0.85]
        let reps = [5, 3, 2]
        let sets = steps.enumerated().map { i, p in
            let raw = barWeight + (total - barWeight) * p
            let step = kgMode ? 2.5 : 5
            let rounded = (raw / step).rounded() * step
            return "\(fmt(rounded)) x \(reps[i])"
        }
        return "warm up: " + sets.joined(separator: ", ") + " " + unit
    }

    /// The smallest step worth making, in whatever unit the app is sitting in.
    private func jump(_ barbell: Bool) -> String {
        if barbell { return kgMode ? "two and a half kilos" : "five pounds" }
        return "one pin"
    }

    /// 2026-12-22 reads as 12/22 on a row that is already crowded.
    private func shortDate(_ iso: String) -> String {
        let parts = iso.split(separator: "-")
        guard parts.count == 3 else { return iso }
        return "\(parts[1])/\(parts[2])"
    }

    /// Last session's numbers, plus the one word of direction this lift needs.
    private func lastTimeLine(_ ex: Exercise) -> String? {
        guard let lt = lastDone[liftKey(ex)], lt.sets > 0 else { return nil }
        var head = "last \(shortDate(lt.date)): \(fmt(lt.weight)) \(lt.unit), \(lt.sets) of \(lt.planned)"
        if !lt.effort.isEmpty { head += " " + lt.effort }
        if lt.sets < lt.planned {
            return head + " - same weight, finish all \(lt.planned)"
        }
        if lt.effort == "hard" {
            return head + " - same weight again"
        }
        return head + " - " + jump(barbell(ex)) + " more"
    }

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
            .scrollDismissesKeyboard(.immediately)
        }
        .background(paper.ignoresSafeArea())
        .preferredColorScheme(.light)
        .safeAreaInset(edge: .bottom) { footer }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("done") { typing = nil }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(lav)
            }
        }
        .overlay { if showDone { donePanel } }
        .sheet(isPresented: $showSync) { SyncSheet(showing: $showSync) }
        .sheet(isPresented: $showLog) { HistoryView(sessions: historyRows, loading: logLoading) }
        .alert("Weigh-in", isPresented: $showWeigh) {
            TextField(unit, text: $weighIn)
                .keyboardType(.decimalPad)
            Button("Save") { pushWeighIn() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Sunday weigh-in, in " + (kgMode ? "kilos." : "pounds."))
        }
        .confirmationDialog("Instead of the programmed lift",
                            isPresented: Binding(get: { swapTarget != nil },
                                                 set: { if !$0 { swapTarget = nil } }),
                            titleVisibility: .visible,
                            presenting: swapTarget) { ex in
            ForEach(ex.alts) { a in
                Button(a.name) { apply(ex, a) }
            }
            if alt(ex) != nil {
                Button("Back to " + ex.name) { apply(ex, nil) }
            }
            Button("Cancel", role: .cancel) { }
        } message: { ex in
            Text(ex.alts.map { $0.name + " (" + $0.note + ")" }.joined(separator: "\n") + "\n\nYour pick stays until you switch back.")
        }
        .onReceive(heart) { _ in
            now = Date()
            if let end = restEnd, end.timeIntervalSinceNow <= 0 {
                if holding {
                    // Still above 120: keep the bar up and take the alert back.
                    RestAlerts.shared.cancel()
                } else {
                    setRest(nil)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            }
        }
        .onAppear {
            load()
            Task { await mergeFromLog() }
            RestAlerts.shared.ask()
            HeartReader.shared.start()
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: ticks) { save() }
        .onChange(of: weights) { save() }
        .onChange(of: effort) { save() }
        .onChange(of: easyStreak) { save() }
        .onChange(of: swaps) { save() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text("NEXT UP")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.7)
                    .foregroundStyle(lav)
                Spacer()
                HStack(spacing: 2) {
                    ForEach([true, false], id: \.self) { kg in
                        Button {
                            if kg != kgMode { unitToggle() }
                        } label: {
                            Text(kg ? "KG" : "LB")
                                .font(.system(size: 11, weight: .bold))
                                .tracking(0.7)
                                .foregroundStyle(kgMode == kg ? .white : soft)
                                .frame(width: 34, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(kgMode == kg ? AnyShapeStyle(hotGrad) : AnyShapeStyle(lav.opacity(0.05)))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(kgMode == kg ? Color.clear : lav.opacity(0.28), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.trailing, 12)
                Button {
                    openLog()
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(soft)
                        .padding(.trailing, 12)
                }
                .buttonStyle(.plain)
                Button {
                    showWeigh = true
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                } label: {
                    Image(systemName: "scalemass")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(soft)
                        .padding(.trailing, 12)
                }
                .buttonStyle(.plain)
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
                    setRest(nil)
                    RestAlerts.shared.cancel()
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
        let swapAlt = alt(ex)
        let hot = LinearGradient(colors: [Color(red: 0.79, green: 0.72, blue: 1.0), lav],
                                 startPoint: .topLeading, endPoint: .bottomTrailing)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(shown(ex))
                    .font(.system(size: 14.5))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(ink)
                Button {
                    swapTarget = ex
                    UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(swapAlt == nil ? soft.opacity(0.55) : lav)
                        .padding(.vertical, 4)
                        .padding(.horizontal, 3)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
                Text("\(count) x \(ex.reps)")
                    .font(.system(size: 11))
                    .foregroundStyle(soft)
            }

            VStack(spacing: 5) {
                ForEach(0..<count, id: \.self) { s in
                    HStack(spacing: 8) {
                        Text("set \(s + 1)")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(done.contains(s) ? lav : soft.opacity(0.9))
                            .frame(width: 38, alignment: .leading)
                        TextField(unit, value: Binding(
                            get: { weightFor(lift, s) },
                            set: { setWeight(lift, s, $0) }
                        ), format: .number)
                        .keyboardType(.decimalPad)
                        .focused($typing, equals: "\(lift)#\(s)")
                        .multilineTextAlignment(.trailing)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(ink)
                        .frame(width: 54)
                        .padding(.vertical, 4)
                        .padding(.horizontal, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(done.contains(s) ? lav.opacity(0.10) : lav.opacity(0.04))
                        )
                        Text(unit)
                            .font(.system(size: 10))
                            .foregroundStyle(soft.opacity(0.85))
                        Spacer(minLength: 0)
                        Button {
                            toggle(key, s, rest: ex.rest + extraRest, lift: shown(ex))
                        } label: {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(done.contains(s) ? AnyShapeStyle(hot) : AnyShapeStyle(Color.clear))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(done.contains(s) ? Color.clear : lav.opacity(0.40), lineWidth: 1.5)
                                )
                                .overlay(
                                    Text(done.contains(s) ? "done" : "\(s + 1)")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(done.contains(s) ? .white : lav.opacity(0.65))
                                )
                                .frame(width: 34, height: 28)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 6) {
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

            if let s = swapAlt {
                Text("instead of " + ex.name + " - " + s.note)
                    .font(.system(size: 10.5).italic())
                    .foregroundStyle(lav.opacity(0.9))
            } else if barbell(ex) {
                Text("rack taken? tap the arrows")
                    .font(.system(size: 10.5).italic())
                    .foregroundStyle(soft.opacity(0.85))
            }

            if let hint = plateHint(lift, barbell: barbell(ex)) {
                Text(hint)
                    .font(.system(size: 10.5))
                    .foregroundStyle(soft)
            }

            if let warm = warmupHint(lift, barbell: barbell(ex)) {
                Text(warm)
                    .font(.system(size: 10.5))
                    .foregroundStyle(soft.opacity(0.85))
            }

            if let last = lastTimeLine(ex) {
                Text(last)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(lav.opacity(0.9))
            }

            if (easyStreak[lift] ?? 0) >= 2 {
                Text(barbell(ex) ? (kgMode ? "easy twice, add two and a half kilos." : "easy twice, add five pounds.") : "easy twice, up one notch.")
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

                if heartRate.bpm > 0 {
                    Text("\(heartRate.bpm)")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(holding ? lav : soft)
                        .frame(minWidth: 28, alignment: .trailing)
                }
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

    /// Past the timer but the heart hasn't come down yet: rest keeps going.
    private var holding: Bool {
        guard let end = restEnd else { return false }
        return end.timeIntervalSinceNow <= 0 && heartRate.bpm > 120
    }

    private var restLabel: String {
        guard let end = restEnd else { return "rest" }
        if holding { return "hold" }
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

    private func toggle(_ key: String, _ setIndex: Int, rest: Int, lift: String) {
        var list = ticks[key] ?? []
        if list.contains(setIndex) {
            list.removeAll { $0 == setIndex }
        } else {
            list.append(setIndex)
            typing = nil
            restTotal = rest
            let end = Date().addingTimeInterval(Double(rest))
            setRest(end)
            RestAlerts.shared.schedule(at: end, label: "\(lift), set \(setIndex + 1) done")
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

    /// Pass nil to put the programmed lift back.
    private func apply(_ ex: Exercise, _ a: Alt?) {
        let key = swapKey(ex)
        let base = keepKey(ex)
        if let a = a {
            swaps[key] = a.id
            kept[base] = a.id
        } else {
            swaps.removeValue(forKey: key)
            kept.removeValue(forKey: base)
        }
        swapTarget = nil
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    /// Switching units carries the numbers with it: kg to lb in fives, lb to kg in
    /// two-and-a-halves. Otherwise twenty kilos silently becomes twenty pounds.
    private func unitToggle() {
        var moved: [String: Double] = [:]
        for (key, value) in weights {
            guard value > 0 else { continue }
            if kgMode {
                moved[key] = max(5, (value * 2.2046226 / 5).rounded() * 5)
            } else {
                moved[key] = max(2.5, (value / 2.2046226 / 2.5).rounded() * 2.5)
            }
        }
        weights = moved
        var movedSets: [String: Double] = [:]
        for (key, value) in setW {
            guard value > 0 else { continue }
            if kgMode {
                movedSets[key] = max(5, (value * 2.2046226 / 5).rounded() * 5)
            } else {
                movedSets[key] = max(2.5, (value / 2.2046226 / 2.5).rounded() * 2.5)
            }
        }
        setW = movedSets
        // The "last time" line has to move too, or a stored 25 kg shows up as 25 lb.
        var movedLast: [String: LastTime] = [:]
        for (key, lt) in lastDone {
            var copy = lt
            if lt.weight > 0 {
                if kgMode {
                    copy.weight = max(5, (lt.weight * 2.2046226 / 5).rounded() * 5)
                    copy.unit = "lb"
                } else {
                    copy.weight = max(2.5, (lt.weight / 2.2046226 / 2.5).rounded() * 2.5)
                    copy.unit = "kg"
                }
            }
            movedLast[key] = copy
        }
        lastDone = movedLast
        kgMode.toggle()
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    private func pushWeighIn() {
        guard let w = Double(weighIn), w > 0 else { return }
        let log = SessionLog(
            date: Plan.todayKey,
            session: "Weigh-in",
            minutes: 0,
            recovery: recovery,
            finishedAt: ISO8601DateFormatter().string(from: Date()),
            sets: [SetLog(exercise: "Bodyweight", sets: 1, planned: 1, weight: w, effort: "good")],
            unit: kgMode ? "kg" : "lb"
        )
        Task { await sync.push(log) }
    }

    private func finish() {
        let log = SessionLog(
            date: Plan.todayKey,
            session: session.title,
            minutes: minutes,
            recovery: recovery,
            finishedAt: ISO8601DateFormatter().string(from: Date()),
            sets: visible.enumerated().map { index, ex -> SetLog in
                let ticked = (ticks[tickKey(ex)] ?? []).sorted()
                return SetLog(
                    exercise: shown(ex),
                    sets: ticked.count,
                    planned: setsFor(ex, index: index),
                    weight: topWeight(liftKey(ex)),
                    effort: effort[liftKey(ex)],
                    perSet: ticked.isEmpty ? nil : ticked.map { weightFor(liftKey(ex), $0) }
                )
            },
            unit: kgMode ? "kg" : "lb"
        )
        Task { await sync.push(log) }

        // Keep what he actually did per lift, so next session opens with the number
        // and the call already on the row instead of him reconstructing it from memory.
        for (index, ex) in visible.enumerated() {
            let lift = liftKey(ex)
            let ticked = (ticks[tickKey(ex)] ?? []).sorted()
            guard !ticked.isEmpty else { continue }
            lastDone[lift] = LastTime(
                date: Plan.todayKey,
                weight: topWeight(lift),
                unit: kgMode ? "kg" : "lb",
                sets: ticked.count,
                planned: setsFor(ex, index: index),
                effort: effort[lift] ?? ""
            )
        }
        effort = [:]
        save()

        rotation = (rotation + 1) % Plan.sessions.count
        setRest(nil)
        RestAlerts.shared.cancel()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        showDone = true
    }

    /// The other phone's finished numbers, pulled once when the screen opens. It only fills a
    /// gap: whatever this phone recorded more recently wins, and a failure changes nothing.
    private func mergeFromLog() async {
        let remote = await sync.pull()
        guard !remote.isEmpty else { return }
        let dayOf: (String) -> Int = { stamp in
            let parts = stamp.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { return 0 }
            return parts[0] * 10000 + parts[1] * 100 + parts[2]
        }
        let intoUnit: (Double, String) -> Double = { v, from in
            if v <= 0 || from.isEmpty() || from == unit { return v }
            if from == "kg" { return max(5, (v * 2.2046226 / 5).rounded() * 5) }
            return max(2.5, (v / 2.2046226 / 2.5).rounded() * 2.5)
        }
        for one in Plan.sessions {
            for ex in one.exercises {
                func take(_ key: String, _ name: String) {
                    guard let r = remote.last(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return }
                    if let local = lastDone[key], dayOf(local.date) >= dayOf(r.last.date) { return }
                    let w = intoUnit(r.last.weight, r.last.unit)
                    if w > 0 { weights[key] = w }
                    var copy = r.last
                    copy.weight = w
                    copy.unit = unit
                    lastDone[key] = copy
                }
                take("\(one.id)|\(ex.id)", ex.name)
                for a in ex.alts { take("\(one.id)|\(ex.id)|\(a.id)", a.name) }
            }
        }
        save()
    }

    private func openLog() {
        showLog = true
        logLoading = true
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        Task {
            let rows = await sync.history()
            historyRows = rows
            logLoading = false
        }
    }

    private func load() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: "ticks"), let v = try? JSONDecoder().decode([String: [Int]].self, from: data) { ticks = v }
        if let data = d.data(forKey: "weights"), let v = try? JSONDecoder().decode([String: Double].self, from: data) { weights = v }
        if let data = d.data(forKey: "setWeights"), let v = try? JSONDecoder().decode([String: Double].self, from: data) { setW = v }
        if let data = d.data(forKey: "effort"), let v = try? JSONDecoder().decode([String: String].self, from: data) { effort = v }
        if let data = d.data(forKey: "lastDone"), let v = try? JSONDecoder().decode([String: LastTime].self, from: data) { lastDone = v }
        let storedEnd = d.double(forKey: "restEndAt")
        if storedEnd > Date().timeIntervalSince1970 { restEnd = Date(timeIntervalSince1970: storedEnd) }
        if let data = d.data(forKey: "easyStreak"), let v = try? JSONDecoder().decode([String: Int].self, from: data) { easyStreak = v }
        if let data = d.data(forKey: "swaps"), let v = try? JSONDecoder().decode([String: String].self, from: data) {
            swaps = v.filter { $0.key.hasPrefix(Plan.todayKey + "|") }
        }
        if let data = d.data(forKey: "kept"), let v = try? JSONDecoder().decode([String: String].self, from: data) {
            kept = v
            for (base, altId) in v {
                swaps[Plan.todayKey + "|" + base] = altId
            }
        }
    }

    private func save() {
        let d = UserDefaults.standard
        if let data = try? JSONEncoder().encode(ticks) { d.set(data, forKey: "ticks") }
        if let data = try? JSONEncoder().encode(weights) { d.set(data, forKey: "weights") }
        if let data = try? JSONEncoder().encode(setW) { d.set(data, forKey: "setWeights") }
        if let data = try? JSONEncoder().encode(effort) { d.set(data, forKey: "effort") }
        if let data = try? JSONEncoder().encode(easyStreak) { d.set(data, forKey: "easyStreak") }
        if let data = try? JSONEncoder().encode(swaps) { d.set(data, forKey: "swaps") }
        if let data = try? JSONEncoder().encode(kept) { d.set(data, forKey: "kept") }
        if let data = try? JSONEncoder().encode(lastDone) { d.set(data, forKey: "lastDone") }
    }
}

/// One lift, one session, kept on the phone so the next session can read it back.
struct LastTime: Codable {
    var date: String
    var weight: Double
    var unit: String
    var sets: Int
    var planned: Int
    var effort: String
}
