package com.jeremias.gain

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject

/** One lift, one session, kept on the phone so the next session can read it back. */
data class LastTime(
    val date: String,
    val weight: Double,
    val unit: String,
    val sets: Int,
    val planned: Int,
    val effort: String
) {
    fun toJson(): JSONObject = JSONObject()
        .put("date", date)
        .put("weight", weight)
        .put("unit", unit)
        .put("sets", sets)
        .put("planned", planned)
        .put("effort", effort)

    companion object {
        fun from(o: JSONObject): LastTime = LastTime(
            o.optString("date", ""),
            o.optDouble("weight", 0.0),
            o.optString("unit", "kg"),
            o.optInt("sets", 0),
            o.optInt("planned", 0),
            o.optString("effort", "")
        )
    }
}

/**
 * Everything the screen needs to survive being closed: the ticked sets, the weights,
 * the swaps he is sticking with and what happened last time.
 *
 * The iPhone keeps this in UserDefaults. Here it is one private SharedPreferences
 * file, encoded as JSON so the shapes match the Swift side one for one.
 */
class Store(ctx: Context) {
    private val prefs: SharedPreferences = ctx.getSharedPreferences("gain", Context.MODE_PRIVATE)

    var rotation: Int
        get() = prefs.getInt("rotation", 0)
        set(v) { prefs.edit().putInt("rotation", v).apply() }

    var recovery: String
        get() = prefs.getString("recovery", "green") ?: "green"
        set(v) { prefs.edit().putString("recovery", v).apply() }

    var minutes: Int
        get() = prefs.getInt("minutes", 60)
        set(v) { prefs.edit().putInt("minutes", v).apply() }

    /** Pounds by default: every barbell in this gym is in pounds. */
    var kgMode: Boolean
        get() = prefs.getBoolean("kgMode", false)
        set(v) { prefs.edit().putBoolean("kgMode", v).apply() }

    /** When the rest ends, epoch millis, 0 for none. Kept so the countdown survives a close. */
    var restEnd: Long
        get() = prefs.getLong("restEnd", 0L)
        set(v) { prefs.edit().putLong("restEnd", v).apply() }

    var weighIn: String
        get() = prefs.getString("weighIn", "") ?: ""
        set(v) { prefs.edit().putString("weighIn", v).apply() }

    /** The GitHub token. Private to this app, never in the repo, never in a log. */
    var token: String
        get() = prefs.getString("token", "") ?: ""
        set(v) { prefs.edit().putString("token", v).apply() }

    var syncStatus: String
        get() = prefs.getString("syncStatus", "not set up yet") ?: "not set up yet"
        set(v) { prefs.edit().putString("syncStatus", v).apply() }

    var strapMac: String
        get() = prefs.getString("strapMac", "") ?: ""
        set(v) { prefs.edit().putString("strapMac", v).apply() }

    var strapName: String
        get() = prefs.getString("strapName", "") ?: ""
        set(v) { prefs.edit().putString("strapName", v).apply() }

    // MARK: - the maps

    fun ticks(): MutableMap<String, MutableList<Int>> {
        val out = mutableMapOf<String, MutableList<Int>>()
        val raw = prefs.getString("ticks", "") ?: ""
        if (raw.isEmpty()) return out
        val o = runCatching { JSONObject(raw) }.getOrNull() ?: return out
        for (key in o.keys()) {
            val list = mutableListOf<Int>()
            val a = o.optJSONArray(key)
            if (a != null) for (i in 0 until a.length()) list.add(a.optInt(i))
            out[key] = list
        }
        return out
    }

    fun saveTicks(v: Map<String, List<Int>>) {
        val o = JSONObject()
        for ((key, list) in v) {
            val a = JSONArray()
            for (n in list) a.put(n)
            o.put(key, a)
        }
        prefs.edit().putString("ticks", o.toString()).apply()
    }

    fun doubles(key: String): MutableMap<String, Double> {
        val out = mutableMapOf<String, Double>()
        val raw = prefs.getString(key, "") ?: ""
        if (raw.isEmpty()) return out
        val o = runCatching { JSONObject(raw) }.getOrNull() ?: return out
        for (k in o.keys()) out[k] = o.optDouble(k, 0.0)
        return out
    }

    fun saveDoubles(key: String, v: Map<String, Double>) {
        val o = JSONObject()
        for ((k, d) in v) o.put(k, d)
        prefs.edit().putString(key, o.toString()).apply()
    }

    fun strings(key: String): MutableMap<String, String> {
        val out = mutableMapOf<String, String>()
        val raw = prefs.getString(key, "") ?: ""
        if (raw.isEmpty()) return out
        val o = runCatching { JSONObject(raw) }.getOrNull() ?: return out
        for (k in o.keys()) out[k] = o.optString(k, "")
        return out
    }

    fun saveStrings(key: String, v: Map<String, String>) {
        val o = JSONObject()
        for ((k, s) in v) o.put(k, s)
        prefs.edit().putString(key, o.toString()).apply()
    }

    fun ints(key: String): MutableMap<String, Int> {
        val out = mutableMapOf<String, Int>()
        val raw = prefs.getString(key, "") ?: ""
        if (raw.isEmpty()) return out
        val o = runCatching { JSONObject(raw) }.getOrNull() ?: return out
        for (k in o.keys()) out[k] = o.optInt(k, 0)
        return out
    }

    fun saveInts(key: String, v: Map<String, Int>) {
        val o = JSONObject()
        for ((k, n) in v) o.put(k, n)
        prefs.edit().putString(key, o.toString()).apply()
    }

    fun lastDone(): MutableMap<String, LastTime> {
        val out = mutableMapOf<String, LastTime>()
        val raw = prefs.getString("lastDone", "") ?: ""
        if (raw.isEmpty()) return out
        val o = runCatching { JSONObject(raw) }.getOrNull() ?: return out
        for (k in o.keys()) {
            val item = o.optJSONObject(k) ?: continue
            out[k] = LastTime.from(item)
        }
        return out
    }

    fun saveLastDone(v: Map<String, LastTime>) {
        val o = JSONObject()
        for ((k, lt) in v) o.put(k, lt.toJson())
        prefs.edit().putString("lastDone", o.toString()).apply()
    }
}
