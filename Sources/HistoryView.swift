import Foundation
import SwiftUI
import UIKit

/// One logged lift, as it came back out of the log.
struct HistoryLift {
    let name: String
    let planned: Int
    let done: Int
    let weight: Double
    let effort: String
}

/// One finished session, from whichever phone did it.
struct HistorySession: Identifiable {
    let id: String
    let date: String
    let session: String
    let unit: String
    let minutes: Int
    let lifts: [HistoryLift]

    var worked: Int { lifts.filter { $0.done > 0 }.count }
    var best: HistoryLift? { lifts.filter { $0.done > 0 }.max { $0.weight < $1.weight } }
}

private let hPaper = Color(red: 0.98, green: 0.973, blue: 1.0)
private let hInk = Color(red: 0.17, green: 0.14, blue: 0.25)
private let hLav = Color(red: 0.49, green: 0.36, blue: 0.94)
private let hSoft = Color(red: 0.61, green: 0.58, blue: 0.72)

private func num(_ v: Double) -> String {
    v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
}

/// The log, read off the repo: every finished session from either phone, newest first.
/// Read-only on purpose: to correct one, finish it again and the push replaces the file.
struct HistoryView: View {
    let sessions: [HistorySession]
    let loading: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var opened: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("LOG")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.7)
                    .foregroundStyle(hLav)
                Text("\(sessions.count) sessions")
                    .font(.system(size: 11))
                    .foregroundStyle(hSoft)
                Spacer()
                Button("close") { dismiss() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(hSoft)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 8)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    if loading && sessions.isEmpty {
                        Text("reading the log...")
                            .font(.system(size: 13))
                            .foregroundStyle(hSoft)
                    }
                    if !loading && sessions.isEmpty {
                        Text("Nothing in the log yet. Finish a session on either phone and it lands here.")
                            .font(.system(size: 13))
                            .foregroundStyle(hSoft)
                    }
                    ForEach(sessions) { s in
                        sessionRow(s)
                        Rectangle()
                            .fill(hLav.opacity(0.10))
                            .frame(height: 1)
                    }
                    Color.clear.frame(height: 24)
                }
                .padding(.horizontal, 20)
            }
        }
        .background(hPaper.ignoresSafeArea())
        .preferredColorScheme(.light)
    }

    @ViewBuilder
    private func sessionRow(_ s: HistorySession) -> some View {
        let showing = opened == s.id
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(s.date)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(hInk)
                Text(s.session)
                    .font(.system(size: 12.5))
                    .foregroundStyle(hLav)
                Spacer()
                Text(beat(s))
                    .font(.system(size: 11))
                    .foregroundStyle(hSoft)
            }
            if showing {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(s.lifts.enumerated()), id: \.offset) { pair in
                        let l = pair.element
                        HStack {
                            Text(l.name)
                                .font(.system(size: 12))
                                .foregroundStyle(hSoft)
                            Spacer()
                            Text(line(l, s.unit))
                                .font(.system(size: 12))
                                .foregroundStyle(l.done > 0 ? hInk : hSoft)
                        }
                    }
                    if s.minutes > 0 {
                        Text("\(s.minutes) min")
                            .font(.system(size: 11))
                            .foregroundStyle(hSoft)
                            .padding(.top, 3)
                    }
                }
                .padding(.top, 7)
            }
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .onTapGesture {
            opened = showing ? nil : s.id
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
    }

    private func beat(_ s: HistorySession) -> String {
        guard let b = s.best else { return "\(s.worked)/\(s.lifts.count)" }
        return num(b.weight) + " " + s.unit + "  " + "\(s.worked)/\(s.lifts.count)"
    }

    private func line(_ l: HistoryLift, _ unit: String) -> String {
        guard l.done > 0 else { return "-" }
        var out = "\(l.done)/\(l.planned)"
        if l.weight > 0 { out += "  " + num(l.weight) + " " + unit }
        if !l.effort.isEmpty { out += "  " + l.effort }
        return out
    }
}
