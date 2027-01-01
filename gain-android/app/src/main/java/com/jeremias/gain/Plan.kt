package com.jeremias.gain

import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** A stand-in for the main lift: same job in the session, different equipment. */
data class Alt(val id: String, val name: String, val bar: Boolean, val note: String)

data class Exercise(
    val id: String,
    val name: String,
    val sets: Int,
    val reps: Int,
    val rest: Int,
    val bar: Boolean,
    val alts: List<Alt>
)

data class Session(val id: String, val title: String, val exercises: List<Exercise>)

object Plan {
    val sessions: List<Session> = listOf(
        Session("cbA", "Chest / Back A", listOf(
            Exercise("bench", "Bench press", 3, 6, 180, true, listOf(
                Alt("smithbench", "Smith machine bench press", false, "plates only, 25 per side"),
                Alt("dbpress", "Dumbbell bench press", false, "dumbbells, flat bench, weight per hand"),
                Alt("chestpress", "Machine chest press", false, "machine, seated"),
                Alt("pushup", "Push-up", false, "bodyweight, feet up to make it harder")
            )),
            Exercise("pulldown", "Lat pulldown", 2, 12, 90, false, listOf(
                Alt("assistedpull", "Assisted pull-up", false, "machine, add weight as it gets easy"),
                Alt("bandpull", "Band pull-down", false, "band over something high")
            )),
            Exercise("crossover", "Cable crossover", 2, 12, 75, false, listOf(
                Alt("dbfly", "Dumbbell fly", false, "dumbbells, flat bench, weight per hand"),
                Alt("pecdeck", "Pec deck", false, "machine")
            )),
            Exercise("csrow", "Chest-supported row", 2, 8, 120, false, listOf(
                Alt("dbrow", "Dumbbell row", false, "one arm, bench for support"),
                Alt("seatedrow", "Seated cable row", false, "cable, chest up")
            )),
            Exercise("kcrow", "Kneeling cable row", 2, 10, 90, false, listOf(
                Alt("machinerow", "Machine row", false, "machine"),
                Alt("invertedrow", "Inverted row", false, "bodyweight, bar at waist height")
            )),
            Exercise("reardelt", "Rear delt fly", 2, 15, 60, false, listOf(
                Alt("facepull", "Face pull", false, "cable and rope"),
                Alt("bentfly", "Bent-over dumbbell fly", false, "dumbbells, light")
            ))
        )),
        Session("legA", "Legs A", listOf(
            Exercise("squat", "Back squat", 2, 6, 180, true, listOf(
                Alt("legpress", "Leg press", false, "machine, plates count as weight"),
                Alt("goblet", "Goblet squat", false, "one dumbbell at the chest"),
                Alt("smithsquat", "Smith machine squat", false, "plates only, weight per side")
            )),
            Exercise("sldl", "Stiff-leg deadlift", 2, 8, 150, true, listOf(
                Alt("dbrdl", "Dumbbell stiff-leg deadlift", false, "dumbbells, same hinge, weight per hand"),
                Alt("backext", "Back extension", false, "bodyweight, add a plate when easy")
            )),
            Exercise("legcurl", "Leg curl", 2, 10, 75, false, listOf(
                Alt("seatedcurl", "Seated leg curl", false, "machine"),
                Alt("ballcurl", "Swiss ball leg curl", false, "bodyweight, slow")
            )),
            Exercise("legext", "Leg extension", 2, 12, 75, false, listOf(
                Alt("lunge", "Walking lunge", false, "bodyweight or dumbbells"),
                Alt("stepup", "Step-up", false, "bench or box, dumbbells once easy")
            )),
            Exercise("adduct", "Hip adduction", 2, 15, 60, false, listOf(
                Alt("cableadduct", "Cable hip adduction", false, "cable at the ankle"),
                Alt("sumo", "Sumo squat", false, "one dumbbell, wide stance")
            )),
            Exercise("calfA", "Calf raise", 3, 15, 60, false, listOf(
                Alt("seatedcalf", "Seated calf raise", false, "machine"),
                Alt("singlecalf", "Single-leg calf raise", false, "on a step, bodyweight")
            ))
        )),
        Session("saA", "Shoulders / Arms A", listOf(
            Exercise("ohp", "Overhead press", 3, 8, 150, true, listOf(
                Alt("dbpress", "Seated dumbbell press", false, "dumbbells, back supported, weight per hand"),
                Alt("machinepress", "Machine shoulder press", false, "machine"),
                Alt("landmine", "Landmine press", false, "bar in a corner, one arm")
            )),
            Exercise("dip", "Weighted dip", 2, 10, 120, false, listOf(
                Alt("assisteddip", "Assisted dip", false, "machine"),
                Alt("cgbench", "Close-grip bench press", true, "bar, hands inside shoulders"),
                Alt("pushdown", "Cable push-down", false, "cable and rope")
            )),
            Exercise("kickback", "Cable kickback", 2, 15, 60, false, listOf(
                Alt("overheadext", "Overhead cable extension", false, "cable and rope"),
                Alt("dbext", "Dumbbell overhead extension", false, "one dumbbell, two hands")
            )),
            Exercise("lateral", "Cable lateral raise", 3, 15, 60, false, listOf(
                Alt("dblateral", "Dumbbell lateral raise", false, "dumbbells, light, weight per hand"),
                Alt("machinelateral", "Machine lateral raise", false, "machine")
            )),
            Exercise("preacher", "Preacher curl", 2, 8, 75, true, listOf(
                Alt("machinecurl", "Machine curl", false, "machine"),
                Alt("dbcurl", "Dumbbell curl", false, "dumbbells, standing, weight per hand")
            )),
            Exercise("hammer", "Hammer curl", 2, 10, 75, false, listOf(
                Alt("ropehammer", "Rope hammer curl", false, "cable and rope"),
                Alt("reversecurl", "Reverse curl", false, "bar, palms down")
            ))
        ))
    )

    val todayKey: String
        get() = SimpleDateFormat("yyyy-M-d", Locale.US).format(Date())
}
