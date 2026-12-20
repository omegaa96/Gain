import Foundation

struct Exercise: Identifiable {
    let id: String
    let name: String
    let sets: Int
    let reps: Int
    let rest: Int
    let bar: Bool
}

struct Session: Identifiable {
    let id: String
    let title: String
    let exercises: [Exercise]
}

enum Plan {
    static let sessions: [Session] = [
        Session(id: "cbA", title: "Chest / Back A", exercises: [
            Exercise(id: "bench", name: "Bench press", sets: 3, reps: 6, rest: 180, bar: true),
            Exercise(id: "pulldown", name: "Lat pulldown", sets: 2, reps: 12, rest: 90, bar: false),
            Exercise(id: "crossover", name: "Cable crossover", sets: 2, reps: 12, rest: 75, bar: false),
            Exercise(id: "csrow", name: "Chest-supported row", sets: 2, reps: 8, rest: 120, bar: false),
            Exercise(id: "kcrow", name: "Kneeling cable row", sets: 2, reps: 10, rest: 90, bar: false),
            Exercise(id: "reardelt", name: "Rear delt fly", sets: 2, reps: 15, rest: 60, bar: false)
        ]),
        Session(id: "legA", title: "Legs A", exercises: [
            Exercise(id: "squat", name: "Back squat", sets: 2, reps: 6, rest: 180, bar: true),
            Exercise(id: "sldl", name: "Stiff-leg deadlift", sets: 2, reps: 8, rest: 150, bar: true),
            Exercise(id: "legcurl", name: "Leg curl", sets: 2, reps: 10, rest: 75, bar: false),
            Exercise(id: "legext", name: "Leg extension", sets: 2, reps: 12, rest: 75, bar: false),
            Exercise(id: "adduct", name: "Hip adduction", sets: 2, reps: 15, rest: 60, bar: false),
            Exercise(id: "calfA", name: "Calf raise", sets: 3, reps: 15, rest: 60, bar: false)
        ]),
        Session(id: "saA", title: "Shoulders / Arms A", exercises: [
            Exercise(id: "ohp", name: "Overhead press", sets: 3, reps: 8, rest: 150, bar: true),
            Exercise(id: "dip", name: "Weighted dip", sets: 2, reps: 10, rest: 120, bar: false),
            Exercise(id: "kickback", name: "Cable kickback", sets: 2, reps: 15, rest: 60, bar: false),
            Exercise(id: "lateral", name: "Cable lateral raise", sets: 3, reps: 15, rest: 60, bar: false),
            Exercise(id: "preacher", name: "Preacher curl", sets: 2, reps: 8, rest: 75, bar: true),
            Exercise(id: "hammer", name: "Hammer curl", sets: 2, reps: 10, rest: 75, bar: false)
        ])
    ]

    static var todayKey: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-M-d"
        return f.string(from: Date())
    }
}
