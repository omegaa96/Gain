package com.jeremias.gain

import android.Manifest
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

val Paper = Color(0xFFFAF8FF)
val Ink = Color(0xFF2B2340)
val Lav = Color(0xFF7D5CF0)
val Soft = Color(0xFF9C94B8)
private val LavLight = Color(0xFFC9B8FF)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            MaterialTheme {
                GainScreen()
            }
        }
    }
}

private fun buzz(ctx: Context, ms: Long) {
    val v = ctx.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator ?: return
    // Missing VIBRATE permission throws a SecurityException, and on a finished session that
    // landed as a crash. The buzz is a nicety; it must never take the screen down with it.
    runCatching {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            v.vibrate(VibrationEffect.createOneShot(ms, VibrationEffect.DEFAULT_AMPLITUDE))
        } else {
            @Suppress("DEPRECATION")
            v.vibrate(ms)
        }
    }
}

@Composable
private fun GainScreen() {
    val ctx = LocalContext.current
    val store = remember { Store(ctx) }
    val sync = remember { Sync(store) }
    val heart = remember { HeartReader(ctx) }
    val alerts = remember { RestAlerts(ctx) }
    val scope = rememberCoroutineScope()

    var rotation by remember { mutableStateOf(store.rotation) }
    var recovery by remember { mutableStateOf(store.recovery) }
    var minutes by remember { mutableStateOf(store.minutes) }
    var kgMode by remember { mutableStateOf(store.kgMode) }
    var weighInText by remember { mutableStateOf(store.weighIn) }
    var ticks by remember { mutableStateOf(store.ticks()) }
    var weights by remember { mutableStateOf(store.doubles("weights")) }
    var setW by remember { mutableStateOf(store.doubles("setWeights")) }
    var effortMap by remember { mutableStateOf(store.strings("effort")) }
    var easyStreak by remember { mutableStateOf(store.ints("easyStreak")) }
    var swaps by remember { mutableStateOf(store.strings("swaps")) }
    var kept by remember { mutableStateOf(store.strings("kept")) }
    var lastDone by remember { mutableStateOf(store.lastDone()) }
    var restEnd by remember { mutableStateOf(store.restEnd.takeIf { it > System.currentTimeMillis() }) }
    var restTotal by remember { mutableStateOf(1) }
    var showDone by remember { mutableStateOf(false) }
    var showSync by remember { mutableStateOf(false) }
    var showWeigh by remember { mutableStateOf(false) }
    var swapTarget by remember { mutableStateOf<Exercise?>(null) }
    var now by remember { mutableStateOf(System.currentTimeMillis()) }
    var showLog by remember { mutableStateOf(false) }
    var logLoading by remember { mutableStateOf(false) }
    var history by remember { mutableStateOf<List<HistorySession>>(emptyList()) }

    // The rest timer outlived the screen before this: the alarm rang, the countdown was gone.
    fun setRest(end: Long?) {
        restEnd = end
        store.restEnd = end ?: 0L
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { heart.start(store) }

    LaunchedEffect(Unit) {
        alerts.ask()
        // A swap he kept survives the night: bring it back onto today's keys.
        val fresh = store.strings("swaps").toMutableMap()
        for ((base, altId) in kept) fresh[Plan.todayKey + "|" + base] = altId
        swaps = fresh

        val wanted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
        heart.start(store)
        if (heart.needsPermission) permissionLauncher.launch(wanted)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            permissionLauncher.launch(arrayOf(Manifest.permission.POST_NOTIFICATIONS))
        }
    }

    LaunchedEffect(Unit) {
        while (true) {
            delay(500)
            now = System.currentTimeMillis()
            val end = restEnd
            if (end != null && now >= end) {
                if (heart.bpm > 120) {
                    alerts.cancel()
                } else {
                    setRest(null)
                    buzz(ctx, 120)
                }
            }
        }
    }

    val session = Plan.sessions[rotation % Plan.sessions.size]

    fun setsFor(ex: Exercise, index: Int): Int {
        if (recovery == "red") return 1
        if (recovery == "yellow" && index >= 3) return max(1, ex.sets - 1)
        return ex.sets
    }

    fun visible(): List<Exercise> {
        var n = if (minutes == 30) 3 else if (minutes == 45) 4 else 6
        if (recovery == "red") n = min(n, 3)
        return session.exercises.take(n)
    }

    fun extraRest(): Int = if (recovery == "yellow") 30 else if (recovery == "red") 60 else 0
    fun tickKey(ex: Exercise): String = "${Plan.todayKey}|${session.id}|${ex.id}"
    fun swapKey(ex: Exercise): String = tickKey(ex)
    fun keepKey(ex: Exercise): String = "${session.id}|${ex.id}"
    fun altOf(ex: Exercise): Alt? {
        val picked = swaps[swapKey(ex)] ?: return null
        return ex.alts.firstOrNull { it.id == picked }
    }
    fun shown(ex: Exercise): String = altOf(ex)?.name ?: ex.name
    fun barbell(ex: Exercise): Boolean = altOf(ex)?.bar ?: ex.bar
    fun liftKey(ex: Exercise): String {
        val a = altOf(ex) ?: return "${session.id}|${ex.id}"
        return "${session.id}|${ex.id}|${a.id}"
    }
    fun weightFor(lift: String, setIndex: Int): Double {
        setW["$lift#$setIndex"]?.let { return it }
        if (setIndex > 0) setW["$lift#${setIndex - 1}"]?.let { return it }
        return weights[lift] ?: 0.0
    }
    fun topWeight(lift: String): Double {
        var best = weights[lift] ?: 0.0
        for (s in 0 until 8) {
            val v = setW["$lift#$s"] ?: continue
            if (v > best) best = v
        }
        return best
    }

    val barWeight = if (kgMode) 20.0 else 44.0
    val unit = if (kgMode) "kg" else "lb"
    val plateSizes = if (kgMode) listOf(20.0, 15.0, 10.0, 5.0, 2.5, 1.25) else listOf(45.0, 35.0, 25.0, 10.0, 5.0, 2.5)

    fun fmt(v: Double): String = if (v == v.roundToInt().toDouble()) v.roundToInt().toString() else String.format(Locale.US, "%.2f", v)

    fun plateHint(lift: String, bar: Boolean): String? {
        if (!bar) return null
        val total = topWeight(lift)
        if (total <= barWeight + 0.01) return null
        var rest = (total - barWeight) / 2
        val out = mutableListOf<Double>()
        for (p in plateSizes) {
            while (rest >= p - 0.01) {
                out.add(p)
                rest -= p
            }
        }
        if (out.isEmpty()) return null
        val shownPlates = out.joinToString(" + ") { fmt(it) }
        if (rest > 0.05) return "each side: $shownPlates  (${fmt(rest)} $unit short)"
        return "each side: $shownPlates $unit"
    }

    fun warmupHint(lift: String, bar: Boolean): String? {
        if (!bar) return null
        // Same number the plate maths uses: his heaviest set, not the first row's weight.
        val total = max(topWeight(lift), weights[lift] ?: 0.0)
        if (total <= barWeight + 10) return null
        val steps = listOf(0.5, 0.7, 0.85)
        val reps = listOf(5, 3, 2)
        val parts = mutableListOf<String>()
        steps.forEachIndexed { i, p ->
            val raw = barWeight + (total - barWeight) * p
            val step = if (kgMode) 2.5 else 5.0
            val rounded = (raw / step).roundToInt() * step
            parts.add("${fmt(rounded)} x ${reps[i]}")
        }
        return "warm up: " + parts.joinToString(", ") + " " + unit
    }

    fun jumpWord(bar: Boolean): String = if (bar) (if (kgMode) "two and a half kilos" else "five pounds") else "one pin"

    fun shortDate(iso: String): String {
        val parts = iso.split("-")
        if (parts.size != 3) return iso
        return "${parts[1]}/${parts[2]}"
    }

    fun lastTimeLine(ex: Exercise): String? {
        val lt = lastDone[liftKey(ex)] ?: return null
        if (lt.sets <= 0) return null
        var head = "last ${shortDate(lt.date)}: ${fmt(lt.weight)} ${lt.unit}, ${lt.sets} of ${lt.planned}"
        if (lt.effort.isNotEmpty()) head += " " + lt.effort
        if (lt.sets < lt.planned) return "$head - same weight, finish all ${lt.planned}"
        if (lt.effort == "hard") return "$head - same weight again"
        return "$head - ${jumpWord(barbell(ex))} more"
    }

    fun saveAll() {
        store.saveTicks(ticks)
        store.saveDoubles("weights", weights)
        store.saveDoubles("setWeights", setW)
        store.saveStrings("effort", effortMap)
        store.saveInts("easyStreak", easyStreak)
        store.saveStrings("swaps", swaps)
        store.saveStrings("kept", kept)
        store.saveLastDone(lastDone)
        store.rotation = rotation
        store.recovery = recovery
        store.minutes = minutes
        store.kgMode = kgMode
    }

    // The other phone's finished numbers, pulled once when the screen opens. It only fills a
    // gap: whatever this phone recorded more recently wins.
    LaunchedEffect(sync.hasToken) {
        if (!sync.hasToken) return@LaunchedEffect
        val remote = sync.pull()
        if (remote.isEmpty()) return@LaunchedEffect
        fun dayOf(s: String): Int {
            val p = s.split("-")
            if (p.size != 3) return 0
            return (p[0].toIntOrNull() ?: 0) * 10000 + (p[1].toIntOrNull() ?: 0) * 100 + (p[2].toIntOrNull() ?: 0)
        }
        fun intoUnit(v: Double, from: String): Double = when {
            v <= 0 -> v
            from.isEmpty() || from == unit -> v
            from == "kg" -> max(5.0, (v * 2.2046226 / 5).roundToInt() * 5.0)
            else -> max(2.5, (v / 2.2046226 / 2.5).roundToInt() * 2.5)
        }
        val nextWeights = weights.toMutableMap()
        val nextLast = lastDone.toMutableMap()
        fun take(key: String, name: String) {
            val r = remote.lastOrNull { it.name.equals(name, ignoreCase = true) } ?: return
            val local = nextLast[key]
            if (local != null && dayOf(local.date) >= dayOf(r.last.date)) return
            val w = intoUnit(r.last.weight, r.last.unit)
            if (w > 0) nextWeights[key] = w
            nextLast[key] = r.last.copy(weight = w, unit = unit)
        }
        for (s in Plan.sessions) {
            for (ex in s.exercises) {
                take(s.id + "|" + ex.id, ex.name)
                for (a in ex.alts) take(s.id + "|" + ex.id + "|" + a.id, a.name)
            }
        }
        weights = nextWeights
        lastDone = nextLast
        saveAll()
    }

    fun markEffort(word: String, lift: String) {
        val next = effortMap.toMutableMap()
        val streak = easyStreak.toMutableMap()
        if (next[lift] == word) {
            next[lift] = ""
            streak[lift] = 0
            effortMap = next
            easyStreak = streak
            buzz(ctx, 15)
            return
        }
        if (word == "easy") {
            streak[lift] = if (next[lift] == "easy") (streak[lift] ?: 1) + 1 else 1
        } else {
            streak[lift] = 0
        }
        next[lift] = word
        effortMap = next
        easyStreak = streak
        buzz(ctx, 15)
    }

    fun toggleTick(ex: Exercise, setIndex: Int) {
        val key = tickKey(ex)
        val next = ticks.toMutableMap()
        val list = (next[key] ?: mutableListOf<Int>()).toMutableList()
        if (list.contains(setIndex)) {
            list.removeAll { it == setIndex }
        } else {
            list.add(setIndex)
            val rest = ex.rest + extraRest()
            restTotal = rest
            val end = System.currentTimeMillis() + rest * 1000L
            setRest(end)
            alerts.schedule(end, "${shown(ex)}, set ${setIndex + 1} done")
            buzz(ctx, 25)
        }
        next[key] = list
        ticks = next
        saveAll()
    }

    fun applySwap(ex: Exercise, a: Alt?) {
        val key = swapKey(ex)
        val base = keepKey(ex)
        val nextSwaps = swaps.toMutableMap()
        val nextKept = kept.toMutableMap()
        if (a != null) {
            nextSwaps[key] = a.id
            nextKept[base] = a.id
        } else {
            nextSwaps.remove(key)
            nextKept.remove(base)
        }
        swaps = nextSwaps
        kept = nextKept
        swapTarget = null
        saveAll()
    }

    fun unitToggle() {
        fun move(v: Double): Double = if (kgMode) max(5.0, (v * 2.2046226 / 5).roundToInt() * 5.0) else max(2.5, (v / 2.2046226 / 2.5).roundToInt() * 2.5)
        val moved = weights.toMutableMap()
        for (k in moved.keys.toList()) {
            val v = moved[k] ?: 0.0
            if (v > 0) moved[k] = move(v)
        }
        weights = moved
        val movedSets = setW.toMutableMap()
        for (k in movedSets.keys.toList()) {
            val v = movedSets[k] ?: 0.0
            if (v > 0) movedSets[k] = move(v)
        }
        setW = movedSets
        val movedLast = lastDone.toMutableMap()
        for (k in movedLast.keys.toList()) {
            val lt = movedLast[k] ?: continue
            if (lt.weight > 0) {
                movedLast[k] = lt.copy(weight = move(lt.weight), unit = if (kgMode) "lb" else "kg")
            }
        }
        lastDone = movedLast
        kgMode = !kgMode
        saveAll()
    }

    fun pushWeighIn() {
        val w = weighInText.toDoubleOrNull() ?: return
        if (w <= 0) return
        store.weighIn = weighInText
        val log = SessionLog(
            date = Plan.todayKey,
            session = "Weigh-in",
            minutes = 0,
            recovery = recovery,
            finishedAt = isoNow(),
            sets = listOf(SetLog("Bodyweight", 1, 1, w, "good", null)),
            unit = if (kgMode) "kg" else "lb"
        )
        scope.launch { sync.push(log) }
    }

    fun finish() {
        val vis = visible()
        val log = SessionLog(
            date = Plan.todayKey,
            session = session.title,
            minutes = minutes,
            recovery = recovery,
            finishedAt = isoNow(),
            sets = vis.mapIndexed { index, ex ->
                val ticked = (ticks[tickKey(ex)] ?: mutableListOf<Int>()).sorted()
                val lift = liftKey(ex)
                SetLog(
                    exercise = shown(ex),
                    sets = ticked.size,
                    planned = setsFor(ex, index),
                    weight = topWeight(lift),
                    effort = effortMap[lift] ?: "",
                    perSet = if (ticked.isEmpty()) null else ticked.map { weightFor(lift, it) }
                )
            },
            unit = if (kgMode) "kg" else "lb"
        )
        scope.launch { sync.push(log) }

        val nextLast = lastDone.toMutableMap()
        vis.forEachIndexed { index, ex ->
            val lift = liftKey(ex)
            val ticked = (ticks[tickKey(ex)] ?: mutableListOf<Int>()).sorted()
            if (ticked.isEmpty()) return@forEachIndexed
            nextLast[lift] = LastTime(
                Plan.todayKey,
                topWeight(lift),
                if (kgMode) "kg" else "lb",
                ticked.size,
                setsFor(ex, index),
                effortMap[lift] ?: ""
            )
        }
        lastDone = nextLast
        effortMap = mutableMapOf()
        rotation = (rotation + 1) % Plan.sessions.size
        setRest(null)
        alerts.cancel()
        buzz(ctx, 60)
        saveAll()
        showDone = true
    }

    fun restLabel(): String {
        val end = restEnd ?: return "rest"
        if (now >= end && heart.bpm > 120) return "hold"
        val remaining = max(0, ((end - now) / 1000.0).roundToInt())
        return String.format(Locale.US, "%d:%02d", remaining / 60, remaining % 60)
    }

    fun progress(): Float {
        val end = restEnd ?: return 0f
        val remaining = max(0.0, (end - now).toDouble())
        val total = restTotal.toDouble()
        if (total <= 0) return 0f
        return min(1.0, max(0.0, 1 - remaining / (total * 1000.0))).toFloat()
    }

    Box(modifier = Modifier.fillMaxSize().background(Paper)) {
        Column(modifier = Modifier.fillMaxSize()) {
            Column(modifier = Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 14.dp, bottom = 10.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("NEXT UP", color = Lav, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                    Spacer(Modifier.weight(1f))
                    UnitPill("KG", kgMode) { if (!kgMode) unitToggle() }
                    Spacer(Modifier.width(4.dp))
                    UnitPill("LB", !kgMode) { if (kgMode) unitToggle() }
                    Spacer(Modifier.width(10.dp))
                    Text("log", color = Soft, fontSize = 11.sp, modifier = Modifier.clickable {
                        showLog = true
                        logLoading = true
                        scope.launch { history = sync.history(); logLoading = false }
                    })
                    Spacer(Modifier.width(10.dp))
                    Text("scale", color = Soft, fontSize = 11.sp, modifier = Modifier.clickable { showWeigh = true })
                    Spacer(Modifier.width(10.dp))
                    Text(if (sync.hasToken) "sync" else "off", color = if (sync.hasToken) Lav else Soft, fontSize = 11.sp, modifier = Modifier.clickable { showSync = true })
                    Spacer(Modifier.width(10.dp))
                    Text("<", color = Soft, fontSize = 15.sp, modifier = Modifier.clickable {
                        rotation = (rotation + Plan.sessions.size - 1) % Plan.sessions.size
                        setRest(null)
                        alerts.cancel()
                        store.rotation = rotation
                    })
                }
                Spacer(Modifier.height(2.dp))
                Text(session.title, color = Ink, fontSize = 26.sp, fontWeight = FontWeight.SemiBold)
                Text(
                    when (recovery) {
                        "yellow" -> "Hold the weight. Thirty extra seconds."
                        "red" -> "One set each. Back off today."
                        else -> "Push the weight."
                    },
                    color = Soft, fontSize = 12.5.sp
                )
            }

            Column(
                modifier = Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp)
            ) {
                Row {
                    Chip("Green", recovery == "green") { recovery = "green"; store.recovery = "green" }
                    Spacer(Modifier.width(6.dp))
                    Chip("Yellow", recovery == "yellow") { recovery = "yellow"; store.recovery = "yellow" }
                    Spacer(Modifier.width(6.dp))
                    Chip("Red", recovery == "red") { recovery = "red"; store.recovery = "red" }
                }
                Spacer(Modifier.height(8.dp))
                Row {
                    listOf(30, 45, 60).forEachIndexed { i, n ->
                        if (i > 0) Spacer(Modifier.width(6.dp))
                        Chip("$n", minutes == n) { minutes = n; store.minutes = n }
                    }
                }
                Spacer(Modifier.height(12.dp))

                val vis = visible()
                vis.forEachIndexed { index, ex ->
                    ExerciseRow(
                        ex = ex,
                        index = index,
                        count = setsFor(ex, index),
                        done = ticks[tickKey(ex)] ?: mutableListOf<Int>(),
                        shownName = shown(ex),
                        lift = liftKey(ex),
                        unit = unit,
                        swapAlt = altOf(ex),
                        effort = effortMap[liftKey(ex)] ?: "",
                        easyStreakCount = easyStreak[liftKey(ex)] ?: 0,
                        plateHint = plateHint(liftKey(ex), barbell(ex)),
                        warmupHint = warmupHint(liftKey(ex), barbell(ex)),
                        lastLine = lastTimeLine(ex),
                        isBar = barbell(ex),
                        kgMode = kgMode,
                        weightOf = { s -> weightFor(liftKey(ex), s) },
                        onWeight = { s, v ->
                            val nextSet = setW.toMutableMap()
                            nextSet["${liftKey(ex)}#$s"] = v
                            if (s == 0) {
                                val nextW = weights.toMutableMap()
                                nextW[liftKey(ex)] = v
                                weights = nextW
                            }
                            setW = nextSet
                            val streak = easyStreak.toMutableMap()
                            streak[liftKey(ex)] = 0
                            easyStreak = streak
                            saveAll()
                        },
                        onTick = { s -> toggleTick(ex, s) },
                        onEffort = { word -> markEffort(word, liftKey(ex)) },
                        onSwap = { swapTarget = ex }
                    )
                    if (index != vis.size - 1) {
                        Box(Modifier.fillMaxWidth().height(1.dp).background(Lav.copy(alpha = 0.10f)))
                    }
                }
                Spacer(Modifier.height(18.dp))
            }

            Column(modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 10.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(restLabel(), color = Lav, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                    Spacer(Modifier.width(11.dp))
                    LinearProgressIndicator(
                        progress = { progress() },
                        modifier = Modifier.weight(1f).height(4.dp),
                        color = Lav,
                        trackColor = Lav.copy(alpha = 0.16f)
                    )
                    Spacer(Modifier.width(11.dp))
                    Text(if (heart.bpm > 0) "${heart.bpm}" else "--", color = if (now >= (restEnd ?: Long.MAX_VALUE) && heart.bpm > 120) Lav else Soft, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                }
                Spacer(Modifier.height(10.dp))
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(50.dp)
                        .background(Lav, RoundedCornerShape(16.dp))
                        .clickable { finish() },
                    contentAlignment = Alignment.Center
                ) {
                    Text("Finished", color = Color.White, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        if (showDone) {
            Box(
                modifier = Modifier.fillMaxSize().background(Paper).clickable { showDone = false },
                contentAlignment = Alignment.Center
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.padding(30.dp)) {
                    Text("SESSION DONE", color = Lav, fontSize = 10.sp, fontWeight = FontWeight.Bold)
                    Text("That's it.", color = Ink, fontSize = 30.sp, fontWeight = FontWeight.SemiBold)
                    Text(
                        "Next session is " + Plan.sessions[rotation % Plan.sessions.size].title + ". Sync: " + sync.status + ". Tap anywhere to close.",
                        color = Soft, fontSize = 14.sp, textAlign = TextAlign.Center
                    )
                }
            }
        }
    }

    if (showWeigh) {
        AlertDialog(
            onDismissRequest = { showWeigh = false },
            title = { Text("Weigh-in") },
            text = {
                Column {
                    Text("Sunday weigh-in, in pounds.", color = Soft, fontSize = 13.sp)
                    BasicTextField(
                        value = weighInText,
                        onValueChange = { weighInText = it },
                        textStyle = TextStyle(color = Ink, fontSize = 18.sp),
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                        modifier = Modifier.fillMaxWidth().padding(top = 10.dp)
                            .background(Lav.copy(alpha = 0.06f), RoundedCornerShape(8.dp))
                            .padding(10.dp)
                    )
                }
            },
            confirmButton = {
                TextButton(onClick = { pushWeighIn(); showWeigh = false }) { Text("Save", color = Lav) }
            },
            dismissButton = { TextButton(onClick = { showWeigh = false }) { Text("Cancel", color = Soft) } }
        )
    }

    if (showLog) {
        HistoryScreen(history, logLoading) { showLog = false }
    }

    if (showSync) {
        var tokenText by remember { mutableStateOf(store.token) }
        AlertDialog(
            onDismissRequest = { showSync = false },
            title = { Text("Sync") },
            text = {
                Column {
                    Text(sync.status, color = Soft, fontSize = 13.sp)
                    BasicTextField(
                        value = tokenText,
                        onValueChange = { tokenText = it },
                        textStyle = TextStyle(color = Ink, fontSize = 13.sp),
                        modifier = Modifier.fillMaxWidth().padding(top = 10.dp)
                            .background(Lav.copy(alpha = 0.06f), RoundedCornerShape(8.dp))
                            .padding(10.dp)
                    )
                    Text("GitHub token with Contents write on omegaa96/Gain.", color = Soft, fontSize = 11.sp)
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    store.token = tokenText
                    scope.launch { sync.test() }
                }) { Text("Save and test", color = Lav) }
            },
            dismissButton = { TextButton(onClick = { showSync = false }) { Text("Close", color = Soft) } }
        )
    }

    val target = swapTarget
    if (target != null) {
        AlertDialog(
            onDismissRequest = { swapTarget = null },
            title = { Text("Instead of the programmed lift") },
            text = {
                Column(modifier = Modifier.verticalScroll(rememberScrollState())) {
                    for (a in target.alts) {
                        Text(
                            a.name + " (" + a.note + ")",
                            color = Ink,
                            fontSize = 14.sp,
                            modifier = Modifier.fillMaxWidth().clickable { applySwap(target, a) }.padding(vertical = 8.dp)
                        )
                    }
                    if (altOf(target) != null) {
                        Text(
                            "Back to " + target.name,
                            color = Lav,
                            fontSize = 14.sp,
                            modifier = Modifier.fillMaxWidth().clickable { applySwap(target, null) }.padding(vertical = 8.dp)
                        )
                    }
                }
            },
            confirmButton = { TextButton(onClick = { swapTarget = null }) { Text("Cancel", color = Soft) } }
        )
    }
}

private fun isoNow(): String {
    val f = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
    f.timeZone = TimeZone.getTimeZone("UTC")
    return f.format(Date())
}

@Composable
private fun UnitPill(label: String, on: Boolean, tap: () -> Unit) {
    Box(
        modifier = Modifier
            .width(34.dp)
            .height(24.dp)
            .background(if (on) Lav else Lav.copy(alpha = 0.05f), RoundedCornerShape(8.dp))
            .clickable { tap() },
        contentAlignment = Alignment.Center
    ) {
        Text(label, color = if (on) Color.White else Soft, fontSize = 11.sp, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun Chip(label: String, on: Boolean, tap: () -> Unit) {
    Box(
        modifier = Modifier
            .height(34.dp)
            .background(if (on) Lav else Lav.copy(alpha = 0.05f), RoundedCornerShape(9.dp))
            .clickable { tap() }
            .padding(horizontal = 14.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(label, color = if (on) Color.White else Ink, fontSize = 13.sp, fontWeight = FontWeight.Medium)
    }
}

@Composable
private fun ExerciseRow(
    ex: Exercise,
    index: Int,
    count: Int,
    done: List<Int>,
    shownName: String,
    lift: String,
    unit: String,
    swapAlt: Alt?,
    effort: String,
    easyStreakCount: Int,
    plateHint: String?,
    warmupHint: String?,
    lastLine: String?,
    isBar: Boolean,
    kgMode: Boolean,
    weightOf: (Int) -> Double,
    onWeight: (Int, Double) -> Unit,
    onTick: (Int) -> Unit,
    onEffort: (String) -> Unit,
    onSwap: () -> Unit
) {
    Column(modifier = Modifier.fillMaxWidth().padding(vertical = 9.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(shownName, color = Ink, fontSize = 14.5.sp, fontWeight = FontWeight.Medium)
            Spacer(Modifier.width(6.dp))
            Text("swap", color = if (swapAlt == null) Soft.copy(alpha = 0.6f) else Lav, fontSize = 10.sp, modifier = Modifier.clickable { onSwap() })
            Spacer(Modifier.weight(1f))
            Text("$count x ${ex.reps}", color = Soft, fontSize = 11.sp)
        }

        for (s in 0 until count) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth().padding(vertical = 3.dp)) {
                Text("set ${s + 1}", color = if (done.contains(s)) Lav else Soft, fontSize = 10.5.sp, modifier = Modifier.width(38.dp))
                WeightField(
                    value = weightOf(s),
                    unit = unit,
                    done = done.contains(s),
                    onValue = { v -> onWeight(s, v) }
                )
                Spacer(Modifier.width(8.dp))
                Text(unit, color = Soft, fontSize = 10.sp)
                Spacer(Modifier.weight(1f))
                Box(
                    modifier = Modifier
                        .width(52.dp)
                        .height(30.dp)
                        .background(if (done.contains(s)) Lav else Color.Transparent, RoundedCornerShape(8.dp))
                        .clickable { onTick(s) },
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        if (done.contains(s)) "done" else "${s + 1}",
                        color = if (done.contains(s)) Color.White else Lav.copy(alpha = 0.7f),
                        fontSize = 10.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }
        }

        Spacer(Modifier.height(4.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Spacer(Modifier.weight(1f))
            for (word in listOf("easy", "good", "hard")) {
                val on = effort == word
                Box(
                    modifier = Modifier
                        .padding(start = 6.dp)
                        .height(28.dp)
                        .background(if (on) Lav else Color.Transparent, RoundedCornerShape(9.dp))
                        .clickable { onEffort(word) }
                        .padding(horizontal = 9.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(word, color = if (on) Color.White else Soft, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        if (swapAlt != null) {
            Text("instead of ${ex.name} - ${swapAlt.note}", color = Lav, fontSize = 10.5.sp)
        } else if (isBar) {
            Text("rack taken? tap swap", color = Soft, fontSize = 10.5.sp)
        }
        if (plateHint != null) Text(plateHint, color = Soft, fontSize = 10.5.sp)
        if (warmupHint != null) Text(warmupHint, color = Soft.copy(alpha = 0.85f), fontSize = 10.5.sp)
        if (lastLine != null) Text(lastLine, color = Lav, fontSize = 11.sp, fontWeight = FontWeight.Medium)
        if (easyStreakCount >= 2) {
            Text(
                if (isBar) (if (kgMode) "easy twice, add two and a half kilos." else "easy twice, add five pounds.") else "easy twice, up one notch.",
                color = Lav, fontSize = 11.sp
            )
        }
    }
}

@Composable
private fun WeightField(value: Double, unit: String, done: Boolean, onValue: (Double) -> Unit) {
    val start = if (value > 0) (if (value == value.roundToInt().toDouble()) value.roundToInt().toString() else value.toString()) else ""
    var text by remember(start, unit) { mutableStateOf(start) }
    BasicTextField(
        value = text,
        onValueChange = { input ->
            text = input
            val v = input.replace(",", ".").toDoubleOrNull() ?: 0.0
            onValue(v)
        },
        textStyle = TextStyle(color = Ink, fontSize = 13.sp),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
        singleLine = true,
        modifier = Modifier
            .width(64.dp)
            .background(if (done) Lav.copy(alpha = 0.10f) else Lav.copy(alpha = 0.04f), RoundedCornerShape(8.dp))
            .padding(vertical = 6.dp, horizontal = 8.dp)
    )
}
