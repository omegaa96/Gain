import Foundation

/// A stand-in for the main lift: same job in the session, different equipment.
/// Kept on the movement itself so the row can offer it in one tap.
struct Alt: Identifiable, Hashable {
    let id: String
    let name: String
    let bar: Bool
    let note: String
}

struct Exercise: Identifiable {
    let id: String
    let name: String
    let sets: Int
    let reps: Int
    let rest: Int
    let bar: Bool
    let alts: [Alt]
}

struct Session: Identifiable {
    let id: String
    let title: String
    let exercises: [Exercise]
}

enum Plan {
    static let sessions: [Session] = [
        Session(id: "cbA", title: "Chest / Back A", exercises: [
            Exercise(id: "bench", name: "Bench press", sets: 3, reps: 6, rest: 180, bar: true, alts: [
                // No spotter. Pins in the squat rack are the honest answer; the Smith is the busy-day one.
                Alt(id: "rackbench", name: "Bench in the squat rack", bar: true, note: "same bar, pins at chest height, no spotter"),
                Alt(id: "smithbench", name: "Smith machine bench press", bar: false, note: "plates only, 25 per side"),
                Alt(id: "dbpress", name: "Dumbbell bench press", bar: false, note: "dumbbells, flat bench, weight per hand"),
                Alt(id: "chestpress", name: "Machine chest press", bar: false, note: "machine, seated"),
                Alt(id: "pushup", name: "Push-up", bar: false, note: "bodyweight, feet up to make it harder")
            ]),
            Exercise(id: "pulldown", name: "Lat pulldown", sets: 2, reps: 12, rest: 90, bar: false, alts: [
                Alt(id: "assistedpull", name: "Assisted pull-up", bar: false, note: "machine, add weight as it gets easy"),
                Alt(id: "bandpull", name: "Band pull-down", bar: false, note: "band over something high")
            ]),
            Exercise(id: "crossover", name: "Cable crossover", sets: 2, reps: 12, rest: 75, bar: false, alts: [
                Alt(id: "dbfly", name: "Dumbbell fly", bar: false, note: "dumbbells, flat bench, weight per hand"),
                Alt(id: "pecdeck", name: "Pec deck", bar: false, note: "machine")
            ]),
            Exercise(id: "csrow", name: "Chest-supported row", sets: 2, reps: 8, rest: 120, bar: false, alts: [
                Alt(id: "dbrow", name: "Dumbbell row", bar: false, note: "one arm, bench for support"),
                Alt(id: "seatedrow", name: "Seated cable row", bar: false, note: "cable, chest up")
            ]),
            Exercise(id: "kcrow", name: "Kneeling cable row", sets: 2, reps: 10, rest: 90, bar: false, alts: [
                Alt(id: "machinerow", name: "Machine row", bar: false, note: "machine"),
                Alt(id: "invertedrow", name: "Inverted row", bar: false, note: "bodyweight, bar at waist height")
            ]),
            Exercise(id: "reardelt", name: "Rear delt fly", sets: 2, reps: 15, rest: 60, bar: false, alts: [
                Alt(id: "facepull", name: "Face pull", bar: false, note: "cable and rope"),
                Alt(id: "bentfly", name: "Bent-over dumbbell fly", bar: false, note: "dumbbells, light")
            ])
        ]),
        Session(id: "legA", title: "Legs A", exercises: [
            Exercise(id: "squat", name: "Back squat", sets: 2, reps: 6, rest: 180, bar: true, alts: [
                Alt(id: "legpress", name: "Leg press", bar: false, note: "machine, plates count as weight"),
                Alt(id: "goblet", name: "Goblet squat", bar: false, note: "one dumbbell at the chest"),
                Alt(id: "smithsquat", name: "Smith machine squat", bar: false, note: "plates only, weight per side")
            ]),
            Exercise(id: "sldl", name: "Stiff-leg deadlift", sets: 2, reps: 8, rest: 150, bar: true, alts: [
                Alt(id: "dbrdl", name: "Dumbbell stiff-leg deadlift", bar: false, note: "dumbbells, same hinge, weight per hand"),
                Alt(id: "backext", name: "Back extension", bar: false, note: "bodyweight, add a plate when easy")
            ]),
            Exercise(id: "legcurl", name: "Leg curl", sets: 2, reps: 10, rest: 75, bar: false, alts: [
                Alt(id: "seatedcurl", name: "Seated leg curl", bar: false, note: "machine"),
                Alt(id: "ballcurl", name: "Swiss ball leg curl", bar: false, note: "bodyweight, slow")
            ]),
            Exercise(id: "legext", name: "Leg extension", sets: 2, reps: 12, rest: 75, bar: false, alts: [
                Alt(id: "lunge", name: "Walking lunge", bar: false, note: "bodyweight or dumbbells"),
                Alt(id: "stepup", name: "Step-up", bar: false, note: "bench or box, dumbbells once easy")
            ]),
            Exercise(id: "adduct", name: "Hip adduction", sets: 2, reps: 15, rest: 60, bar: false, alts: [
                Alt(id: "cableadduct", name: "Cable hip adduction", bar: false, note: "cable at the ankle"),
                Alt(id: "sumo", name: "Sumo squat", bar: false, note: "one dumbbell, wide stance")
            ]),
            Exercise(id: "calfA", name: "Calf raise", sets: 3, reps: 15, rest: 60, bar: false, alts: [
                Alt(id: "seatedcalf", name: "Seated calf raise", bar: false, note: "machine"),
                Alt(id: "singlecalf", name: "Single-leg calf raise", bar: false, note: "on a step, bodyweight")
            ])
        ]),
        Session(id: "saA", title: "Shoulders / Arms A", exercises: [
            Exercise(id: "ohp", name: "Overhead press", sets: 3, reps: 8, rest: 150, bar: true, alts: [
                Alt(id: "dbpress", name: "Seated dumbbell press", bar: false, note: "dumbbells, back supported, weight per hand"),
                Alt(id: "machinepress", name: "Machine shoulder press", bar: false, note: "machine"),
                Alt(id: "landmine", name: "Landmine press", bar: false, note: "bar in a corner, one arm")
            ]),
            Exercise(id: "dip", name: "Weighted dip", sets: 2, reps: 10, rest: 120, bar: false, alts: [
                Alt(id: "assisteddip", name: "Assisted dip", bar: false, note: "machine"),
                Alt(id: "cgbench", name: "Close-grip bench press", bar: true, note: "bar, hands inside shoulders"),
                Alt(id: "pushdown", name: "Cable push-down", bar: false, note: "cable and rope")
            ]),
            Exercise(id: "kickback", name: "Cable kickback", sets: 2, reps: 15, rest: 60, bar: false, alts: [
                Alt(id: "overheadext", name: "Overhead cable extension", bar: false, note: "cable and rope"),
                Alt(id: "dbext", name: "Dumbbell overhead extension", bar: false, note: "one dumbbell, two hands")
            ]),
            Exercise(id: "lateral", name: "Cable lateral raise", sets: 3, reps: 15, rest: 60, bar: false, alts: [
                Alt(id: "dblateral", name: "Dumbbell lateral raise", bar: false, note: "dumbbells, light, weight per hand"),
                Alt(id: "machinelateral", name: "Machine lateral raise", bar: false, note: "machine")
            ]),
            Exercise(id: "preacher", name: "Preacher curl", sets: 2, reps: 8, rest: 75, bar: true, alts: [
                Alt(id: "machinecurl", name: "Machine curl", bar: false, note: "machine"),
                Alt(id: "dbcurl", name: "Dumbbell curl", bar: false, note: "dumbbells, standing, weight per hand")
            ]),
            Exercise(id: "hammer", name: "Hammer curl", sets: 2, reps: 10, rest: 75, bar: false, alts: [
                Alt(id: "ropehammer", name: "Rope hammer curl", bar: false, note: "cable and rope"),
                Alt(id: "reversecurl", name: "Reverse curl", bar: false, note: "bar, palms down")
            ])
        ])
    ]

    static var todayKey: String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-M-d"
        return f.string(from: Date())
    }
}
