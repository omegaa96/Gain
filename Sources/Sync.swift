import Foundation
import SwiftUI
import Security

// MARK: - What a finished session looks like on disk

struct SetLog: Codable {
    var exercise: String
    var sets: Int
    var planned: Int
    var weight: Double?
    var effort: String?
    var perSet: [Double]?
}

/// One lift as some phone last logged it, so the other phone can start from the number.
struct RemoteLift {
    let name: String
    let last: LastTime
}

struct SessionLog: Codable {
    var date: String
    var session: String
    var minutes: Int
    var recovery: String
    var finishedAt: String
    var sets: [SetLog]
    var unit: String
}

// MARK: - Token in the keychain (never UserDefaults, never the repo)

enum GainKeychain {
    private static let service = "com.jeremias.gain.sync"
    private static let account = "github-token"

    static func save(_ token: String) {
        let data = Data(token.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attrs: [String: Any] = [kSecValueData as String: data]
        if SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess {
            SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        } else {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    static func read() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data,
              let text = String(data: data, encoding: .utf8),
              !text.isEmpty else { return nil }
        return text
    }

    static func clear() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - Sync

final class GainSync: ObservableObject {
    static let shared = GainSync()

    let owner = "omegaa96"
    let repo = "Gain"
    let branch = "main"

    @Published var status: String = UserDefaults.standard.string(forKey: "gainSyncStatus") ?? "not set up yet"

    var hasToken: Bool { GainKeychain.read() != nil }

    private var api: String { "https://api.github.com/repos/" + owner + "/" + repo + "/contents" }

    private func request(_ url: String, method: String = "GET", body: Data? = nil) -> URLRequest {
        var r = URLRequest(url: URL(string: url)!)
        r.httpMethod = method
        r.setValue("Bearer " + (GainKeychain.read() ?? ""), forHTTPHeaderField: "Authorization")
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        r.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        r.setValue("Gain", forHTTPHeaderField: "User-Agent")
        if let body {
            r.httpBody = body
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return r
    }

    private func note(_ text: String) {
        DispatchQueue.main.async {
            self.status = text
            UserDefaults.standard.set(text, forKey: "gainSyncStatus")
        }
    }

    // A finished session goes up as one small file: sync/logs/2026-12-22-back-b.json
    func push(_ log: SessionLog) async {
        guard hasToken else {
            note("no token yet")
            return
        }

        let stamp = localStamp(log.finishedAt)
        let slug = log.session
            .lowercased()
            .replacingOccurrences(of: " / ", with: "-")
            .replacingOccurrences(of: " ", with: "-")
        let path = "sync/logs/" + stamp + "-" + slug + ".json"

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let json = try? encoder.encode(log) else {
            note("could not encode the session")
            return
        }
        // A second finish on the same day should correct the first one, not be refused:
        // without the sha GitHub answers 422 and the newer numbers are thrown away.
        let existing = await shaOf(path)
        var body: [String: Any] = [
            "message": existing == nil ? "session " + stamp + " " + log.session
                                       : "session " + stamp + " " + log.session + " (corrected)",
            "content": json.base64EncodedString(),
            "branch": branch
        ]
        if let existing { body["sha"] = existing }
        guard let payload = try? JSONSerialization.data(withJSONObject: body) else { return }

        do {
            let (_, response) = try await URLSession.shared.data(for: request(api + "/" + path, method: "PUT", body: payload))
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            switch code {
            case 200, 201:
                note("sent " + stamp + " " + log.session)
                await appendRow(log, stamp: stamp)
            case 401, 403:
                note("token rejected")
            case 422:
                note("already sent for today")
            default:
                note("send failed, code " + String(code))
            }
        } catch {
            note("offline, nothing sent")
        }
    }

    // The day the session happened, in his own timezone rather than UTC.
    private func localStamp(_ iso: String) -> String {
        let when = ISO8601DateFormatter().date(from: iso) ?? Date()
        let day = DateFormatter()
        day.dateFormat = "yyyy-MM-dd"
        day.timeZone = .current
        return day.string(from: when)
    }

    // One small rolling file, sync/index.json: every recent session in a line,
    // so a check is a single read instead of opening each log.
    private func appendRow(_ log: SessionLog, stamp: String) async {
        let path = "sync/index.json"
        var rows: [[String: Any]] = []
        var existing: String? = nil

        if let reply = try? await URLSession.shared.data(for: request(api + "/" + path)),
           (reply.1 as? HTTPURLResponse)?.statusCode == 200,
           let object = (try? JSONSerialization.jsonObject(with: reply.0)) as? [String: Any] {
            existing = object["sha"] as? String
            if let encoded = object["content"] as? String,
               let raw = Data(base64Encoded: encoded.replacingOccurrences(of: "\n", with: "")),
               let old = (try? JSONSerialization.jsonObject(with: raw)) as? [[String: Any]] {
                rows = old
            }
        }

        // One row per session per day: finishing twice replaces the row instead of
        // growing the index, and a row the other phone wrote survives untouched.
        rows.removeAll { ($0["date"] as? String) == stamp && ($0["session"] as? String) == log.session }
        rows.append([
            "date": stamp,
            "session": log.session,
            "minutes": log.minutes,
            "recovery": log.recovery,
            "done": log.sets.reduce(0) { $0 + $1.sets },
            "planned": log.sets.reduce(0) { $0 + $1.planned },
            "top": log.sets.compactMap { $0.weight }.max() ?? 0,
            "unit": log.unit
        ])
        if rows.count > 60 { rows = Array(rows.suffix(60)) }

        guard let raw = try? JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys]) else { return }
        var body: [String: Any] = [
            "message": "index " + stamp + " " + log.session,
            "content": raw.base64EncodedString(),
            "branch": branch
        ]
        if let existing { body["sha"] = existing }
        guard let payload = try? JSONSerialization.data(withJSONObject: body) else { return }
        _ = try? await URLSession.shared.data(for: request(api + "/" + path, method: "PUT", body: payload))
    }

    private func shaOf(_ path: String) async -> String? {
        guard let (data, response) = try? await URLSession.shared.data(for: request(api + "/" + path)),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        return object["sha"] as? String
    }

    private func getJSON(_ url: String) async -> Any? {
        guard let (data, response) = try? await URLSession.shared.data(for: request(url)),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    private func contentsText(_ path: String) async -> String? {
        guard let object = await getJSON(api + "/" + path) as? [String: Any],
              let encoded = object["content"] as? String,
              let raw = Data(base64Encoded: encoded.replacingOccurrences(of: "\n", with: "")) else { return nil }
        return String(data: raw, encoding: .utf8)
    }

    private func dayNumber(_ stamp: String) -> Int? {
        let parts = stamp.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return parts[0] * 10000 + parts[1] * 100 + parts[2]
    }

    // The newest finished number per lift, from whichever phone did it last.
    //
    // The log files are the source of truth, not index.json: the index is a summary that
    // has already lost rows once, so this lists sync/logs and opens the newest file for
    // each session. Nothing here throws: a failure leaves the phone's own history alone.
    func pull() async -> [RemoteLift] {
        guard hasToken else { return [] }
        var out: [RemoteLift] = []
        guard let listing = await getJSON(api + "/sync/logs") as? [[String: Any]] else { return out }

        var newest: [String: (day: Int, path: String)] = [:]
        for file in listing {
            guard let name = file["name"] as? String,
                  let path = file["path"] as? String,
                  name.hasSuffix(".json"), name.count > 13 else { continue }
            guard let day = dayNumber(String(name.prefix(10))) else { continue }
            let slug = String(name.dropFirst(11).dropLast(5))
            if let seen = newest[slug], seen.day >= day { continue }
            newest[slug] = (day, path)
        }

        for entry in newest.values {
            guard let text = await contentsText(entry.path),
                  let log = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any],
                  let sets = log["sets"] as? [[String: Any]] else { continue }
            // Older logs predate the unit field; an absent unit means "same as this phone".
            let unit = log["unit"] as? String ?? ""
            let date = log["date"] as? String ?? ""
            for one in sets {
                guard let name = one["exercise"] as? String, !name.isEmpty else { continue }
                let done = (one["sets"] as? NSNumber)?.intValue ?? 0
                if done <= 0 { continue }
                let weight = (one["weight"] as? NSNumber)?.doubleValue ?? 0
                out.append(RemoteLift(
                    name: name,
                    last: LastTime(date: date, weight: weight, unit: unit, sets: done,
                                   planned: (one["planned"] as? NSNumber)?.intValue ?? 0,
                                   effort: one["effort"] as? String ?? "")
                ))
            }
        }
        if !out.isEmpty { note("pulled \(out.count) lift(s) from the log") }
        return out
    }

    // Every finished session in the log, newest first, for the log screen.
    func history(limit: Int = 40) async -> [HistorySession] {
        guard hasToken else { return [] }
        guard let listing = await getJSON(api + "/sync/logs") as? [[String: Any]] else { return [] }

        var names: [(String, String)] = []
        for f in listing {
            guard let name = f["name"] as? String,
                  let path = f["path"] as? String,
                  name.hasSuffix(".json") else { continue }
            names.append((name, path))
        }
        names.sort { $0.0 > $1.0 }

        var out: [HistorySession] = []
        for pair in names.prefix(limit) {
            let name = pair.0
            let path = pair.1
            guard let text = await contentsText(path),
                  let parsed = try? JSONSerialization.jsonObject(with: Data(text.utf8)),
                  let log = parsed as? [String: Any],
                  let sets = log["sets"] as? [[String: Any]] else { continue }
            var lifts: [HistoryLift] = []
            for one in sets {
                lifts.append(HistoryLift(
                    name: one["exercise"] as? String ?? "",
                    planned: (one["planned"] as? NSNumber)?.intValue ?? 0,
                    done: (one["sets"] as? NSNumber)?.intValue ?? 0,
                    weight: (one["weight"] as? NSNumber)?.doubleValue ?? 0,
                    effort: one["effort"] as? String ?? ""
                ))
            }
            out.append(HistorySession(
                id: name,
                date: log["date"] as? String ?? String(name.prefix(10)),
                session: log["session"] as? String ?? "",
                unit: log["unit"] as? String ?? "",
                minutes: (log["minutes"] as? NSNumber)?.intValue ?? 0,
                lifts: lifts
            ))
        }
        return out
    }

    // Plain check that the token works and the repo is reachable.
    func test() async {
        guard hasToken else {
            note("no token yet")
            return
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request(api))
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code == 200 {
                let names = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]]
                let has = names?.contains { ($0["name"] as? String) == "Sources" } ?? false
                note(has ? "connected, Gain repo found" : "connected, but that is not Gain")
            } else {
                note("check failed, code " + String(code))
            }
        } catch {
            note("check failed, no network")
        }
    }
}

// MARK: - The little settings sheet

struct SyncSheet: View {
    @Binding var showing: Bool
    @ObservedObject var sync = GainSync.shared
    @ObservedObject var heartRate = HeartReader.shared
    @State private var token: String = ""

    private let paper = Color(red: 0.98, green: 0.973, blue: 1.0)
    private let ink = Color(red: 0.17, green: 0.14, blue: 0.25)
    private let lav = Color(red: 0.49, green: 0.36, blue: 0.94)
    private let soft = Color(red: 0.61, green: 0.58, blue: 0.72)

    var body: some View {
        ZStack {
            paper.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                Text("SYNC")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.7)
                    .foregroundStyle(lav)
                Text("GitHub token")
                    .font(.system(size: 26, weight: .semibold, design: .serif))
                    .foregroundStyle(ink)
                Text("Paste the token once. It lives in the phone's keychain, never in the repo.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(soft)

                Divider().overlay(lav.opacity(0.15))

                Text("STRAP")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.7)
                    .foregroundStyle(lav)
                Text("Which band the rest timer listens to. It remembers the one it connected to first, so a second band in the room can't take its place.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(soft)

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(heartRate.connected
                         ? (heartRate.strapName.isEmpty ? "connected" : heartRate.strapName)
                         : (heartRate.bluetoothOff ? "Bluetooth is off" : "not connected"))
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(ink)
                    Spacer()
                    if heartRate.bpm > 0 {
                        Text("\(heartRate.bpm) bpm")
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(lav)
                    }
                }

                Button {
                    heartRate.forgetStrap()
                } label: {
                    Text("Pick a different strap")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(lav)
                }
                .buttonStyle(.plain)

                SecureField("github_pat_...", text: $token)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 13, design: .monospaced))
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).stroke(lav.opacity(0.3)))
                    .foregroundStyle(ink)

                HStack(spacing: 10) {
                    Button {
                        GainKeychain.save(token.trimmingCharacters(in: .whitespacesAndNewlines))
                        Task { await sync.test() }
                    } label: {
                        Text("Save")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 13).fill(lav))
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await sync.test() }
                    } label: {
                        Text("Check")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(lav)
                            .frame(width: 90, height: 44)
                            .background(RoundedRectangle(cornerRadius: 13).stroke(lav.opacity(0.35)))
                    }
                    .buttonStyle(.plain)
                }

                Text(sync.status)
                    .font(.system(size: 12.5))
                    .foregroundStyle(ink)

                Spacer()

                Button { showing = false } label: {
                    Text("Done")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(soft)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                }
                .buttonStyle(.plain)
            }
            .padding(22)
        }
        .preferredColorScheme(.light)
    }
}
