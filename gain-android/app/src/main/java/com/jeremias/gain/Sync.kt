package com.jeremias.gain

import android.util.Base64
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone
import java.util.Date

// MARK: - What a finished session looks like on disk

data class SetLog(
    val exercise: String,
    val sets: Int,
    val planned: Int,
    val weight: Double?,
    val effort: String?,
    val perSet: List<Double>?
)

data class SessionLog(
    val date: String,
    val session: String,
    val minutes: Int,
    val recovery: String,
    val finishedAt: String,
    val sets: List<SetLog>,
    val unit: String
)

/** One lift as some phone last logged it, so the other phone can start from the number. */
data class RemoteLift(val name: String, val last: LastTime)

/**
 * A finished session goes up to the same repo the iPhone writes to, so the two
 * phones build one history instead of two. Since 2027-01-02 the reading half is
 * here too: pull() hands the newest finished number per lift back to the screen.
 */
class Sync(private val store: Store) {
    private val owner = "omegaa96"
    private val repo = "Gain"
    private val branch = "main"

    var status by mutableStateOf(store.syncStatus)
    val hasToken: Boolean get() = store.token.isNotEmpty()

    private fun api(): String = "https://api.github.com/repos/$owner/$repo/contents"

    private fun request(url: String, method: String, body: ByteArray?): HttpURLConnection {
        val c = URL(url).openConnection() as HttpURLConnection
        c.requestMethod = method
        c.setRequestProperty("Authorization", "Bearer " + store.token)
        c.setRequestProperty("Accept", "application/vnd.github+json")
        c.setRequestProperty("X-GitHub-Api-Version", "2022-11-28")
        c.setRequestProperty("User-Agent", "Gain")
        if (body != null) {
            c.doOutput = true
            c.setRequestProperty("Content-Type", "application/json")
            c.outputStream.write(body)
        }
        return c
    }

    /** A GET that returns the body as text, or null for any non-200. */
    private fun getText(url: String): String? {
        val c = request(url, "GET", null)
        return try {
            if (c.responseCode == 200) c.inputStream.bufferedReader().use { it.readText() }
            else { c.errorStream?.close(); null }
        } catch (e: Exception) {
            null
        }
    }

    /** yyyy-M-d or yyyy-MM-dd to one comparable number. */
    private fun dayNumber(stamp: String): Int? {
        val p = stamp.split("-")
        if (p.size != 3) return null
        val y = p[0].toIntOrNull() ?: return null
        val m = p[1].toIntOrNull() ?: return null
        val d = p[2].toIntOrNull() ?: return null
        return y * 10000 + m * 100 + d
    }

    private fun note(text: String) {
        status = text
        store.syncStatus = text
    }

    private fun jsonOf(log: SessionLog): JSONObject {
        val o = JSONObject()
        o.put("date", log.date)
        o.put("session", log.session)
        o.put("minutes", log.minutes)
        o.put("recovery", log.recovery)
        o.put("finishedAt", log.finishedAt)
        o.put("unit", log.unit)
        val arr = JSONArray()
        for (s in log.sets) {
            val one = JSONObject()
            one.put("exercise", s.exercise)
            one.put("sets", s.sets)
            one.put("planned", s.planned)
            if (s.weight != null) one.put("weight", s.weight) else one.put("weight", JSONObject.NULL)
            if (s.effort != null) one.put("effort", s.effort) else one.put("effort", JSONObject.NULL)
            if (s.perSet != null) {
                val per = JSONArray()
                for (d in s.perSet) per.put(d)
                one.put("perSet", per)
            } else {
                one.put("perSet", JSONObject.NULL)
            }
            arr.put(one)
        }
        o.put("sets", arr)
        return o
    }

    suspend fun push(log: SessionLog) {
        if (!hasToken) {
            note("no token yet")
            return
        }
        val stamp = localStamp(log.finishedAt)
        val slug = log.session
            .lowercase(Locale.US)
            .replace(" / ", "-")
            .replace(" ", "-")
        val path = "sync/logs/" + stamp + "-" + slug + ".json"

        val payload = JSONObject()
        payload.put("content", Base64.encodeToString(jsonOf(log).toString().toByteArray(), Base64.NO_WRAP))
        payload.put("branch", branch)

        withContext(Dispatchers.IO) {
            try {
                // A second finish on the same day should correct the first one, not be refused:
                // without the sha GitHub answers 422 and the newer numbers are lost.
                val existing = runCatching {
                    JSONObject(getText(api() + "/" + path) ?: "{}").optString("sha", "")
                }.getOrDefault("")
                payload.put("message", if (existing.isEmpty()) "session $stamp ${log.session}"
                                         else "session $stamp ${log.session} (corrected)")
                if (existing.isNotEmpty()) payload.put("sha", existing)
                val c = request(api() + "/" + path, "PUT", payload.toString().toByteArray())
                val code = c.responseCode
                if (code in 200..299) c.inputStream?.close() else c.errorStream?.close()
                when (code) {
                    200, 201 -> {
                        note("sent $stamp ${log.session}")
                        appendRow(log, stamp)
                    }
                    401, 403 -> note("token rejected")
                    else -> note("send failed, code $code")
                }
            } catch (e: Exception) {
                note("offline, nothing sent")
            }
        }
    }

    /** The day the session happened, in his own timezone rather than UTC. */
    private fun localStamp(iso: String): String {
        val when0 = runCatching { iso8601.parse(iso) }.getOrNull() ?: Date()
        val day = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        day.timeZone = TimeZone.getDefault()
        return day.format(when0)
    }

    private val iso8601: SimpleDateFormat
        get() = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply {
            timeZone = TimeZone.getTimeZone("UTC")
        }

    /**
     * One small rolling file, sync/index.json: every recent session in a line, so a
     * check is a single read instead of opening each log.
     */
    private fun appendRow(log: SessionLog, stamp: String) {
        val path = "sync/index.json"
        val rows = LinkedHashMap<String, JSONObject>()
        var existing: String? = null

        try {
            val text = getText(api() + "/" + path)
            if (text != null) {
                val object0 = JSONObject(text)
                existing = object0.optString("sha", "")
                val encoded = object0.optString("content", "")
                if (encoded.isNotEmpty()) {
                    val raw = String(Base64.decode(encoded.replace("\n", ""), Base64.DEFAULT))
                    val old = runCatching { JSONArray(raw) }.getOrNull()
                    // One row per session per day: finishing twice replaces the row instead
                    // of growing the index, and a row the other phone wrote is kept.
                    if (old != null) for (i in 0 until old.length()) {
                        val r = old.optJSONObject(i) ?: continue
                        rows[r.optString("date") + "|" + r.optString("session")] = r
                    }
                }
            }
        } catch (e: Exception) {
            // A missing index is not a failure: it is the first session.
        }

        val row = JSONObject()
        row.put("date", stamp)
        row.put("session", log.session)
        row.put("minutes", log.minutes)
        row.put("recovery", log.recovery)
        var done = 0
        var planned = 0
        var top = 0.0
        for (s in log.sets) {
            done += s.sets
            planned += s.planned
            val w = s.weight ?: 0.0
            if (w > top) top = w
        }
        row.put("done", done)
        row.put("planned", planned)
        row.put("top", top)
        row.put("unit", log.unit)
        rows[stamp + "|" + log.session] = row
        if (rows.size > 60) {
            for (k in rows.keys.toList().take(rows.size - 60)) rows.remove(k)
        }

        val array = JSONArray()
        for (r in rows.values) array.put(r)

        val payload = JSONObject()
        payload.put("message", "index $stamp ${log.session}")
        payload.put("content", Base64.encodeToString(array.toString().toByteArray(), Base64.NO_WRAP))
        payload.put("branch", branch)
        if (existing != null && existing!!.isNotEmpty()) payload.put("sha", existing)

        try {
            val c = request(api() + "/" + path, "PUT", payload.toString().toByteArray())
            c.responseCode
            c.inputStream?.close()
        } catch (e: Exception) {
            // The log itself is already up; the index can wait for the next session.
        }
    }

    /**
     * The newest finished number per lift, from whichever phone did it last.
     *
     * The log files are the source of truth, not index.json: the index is a summary that
     * has already lost rows once, so this lists sync/logs and opens the newest file for
     * each session. Nothing here throws: a failure just leaves the phone's own history alone.
     */
    suspend fun pull(): List<RemoteLift> = withContext(Dispatchers.IO) {
        val out = mutableListOf<RemoteLift>()
        if (!hasToken) return@withContext out
        try {
            val listing = getText(api() + "/sync/logs") ?: return@withContext out
            val files = runCatching { JSONArray(listing) }.getOrNull() ?: return@withContext out
            val newest = HashMap<String, Pair<Int, String>>()
            for (i in 0 until files.length()) {
                val o = files.optJSONObject(i) ?: continue
                val name = o.optString("name", "")
                val path = o.optString("path", "")
                if (!name.endsWith(".json") || name.length < 13 || path.isEmpty()) continue
                val stamp = name.take(10)
                val day = dayNumber(stamp) ?: continue
                val slug = name.substring(11).removeSuffix(".json")
                val seen = newest[slug]
                if (seen == null || day > seen.first) newest[slug] = day to path
            }
            for (entry in newest.values) {
                val text = getText(api() + "/" + entry.second) ?: continue
                val encoded = runCatching { JSONObject(text).optString("content", "") }.getOrDefault("")
                if (encoded.isEmpty()) continue
                val raw = String(Base64.decode(encoded.replace("\n", ""), Base64.DEFAULT))
                val log = runCatching { JSONObject(raw) }.getOrNull() ?: continue
                // Older logs predate the unit field; an absent unit means "same as this phone".
                val unit = log.optString("unit", "")
                val date = log.optString("date", "")
                val sets = log.optJSONArray("sets") ?: continue
                for (j in 0 until sets.length()) {
                    val s = sets.optJSONObject(j) ?: continue
                    val name = s.optString("exercise", "")
                    val done = s.optInt("sets", 0)
                    val weight = if (s.isNull("weight")) 0.0 else s.optDouble("weight", 0.0)
                    if (name.isEmpty() || done <= 0) continue
                    out.add(RemoteLift(name, LastTime(date, weight, unit, done, s.optInt("planned", 0), s.optString("effort", ""))))
                }
            }
            if (out.isNotEmpty()) note("pulled ${out.size} lift(s) from the log")
        } catch (e: Exception) {
            // Offline, or nothing shared yet.
        }
        out
    }

    /**
     * Every finished session in the log, newest first, for the log screen.
     * Read-only: correcting a session means finishing it again, which now updates the file.
     */
    suspend fun history(limit: Int = 40): List<HistorySession> = withContext(Dispatchers.IO) {
        val out = mutableListOf<HistorySession>()
        if (!hasToken) return@withContext out
        try {
            val listing = getText(api() + "/sync/logs") ?: return@withContext out
            val files = runCatching { JSONArray(listing) }.getOrNull() ?: return@withContext out
            val names = mutableListOf<Pair<String, String>>()
            for (i in 0 until files.length()) {
                val o = files.optJSONObject(i) ?: continue
                val name = o.optString("name", "")
                if (name.endsWith(".json")) names.add(name to o.optString("path", ""))
            }
            names.sortByDescending { it.first }
            for ((_, path) in names.take(limit)) {
                if (path.isEmpty()) continue
                val text = getText(api() + "/" + path) ?: continue
                val encoded = runCatching { JSONObject(text).optString("content", "") }.getOrDefault("")
                if (encoded.isEmpty()) continue
                val raw = String(Base64.decode(encoded.replace("\n", ""), Base64.DEFAULT))
                val log = runCatching { JSONObject(raw) }.getOrNull() ?: continue
                val lifts = mutableListOf<HistoryLift>()
                val sets = log.optJSONArray("sets") ?: JSONArray()
                for (j in 0 until sets.length()) {
                    val one = sets.optJSONObject(j) ?: continue
                    lifts.add(
                        HistoryLift(
                            name = one.optString("exercise", ""),
                            planned = one.optInt("planned", 0),
                            done = one.optInt("sets", 0),
                            weight = if (one.isNull("weight")) 0.0 else one.optDouble("weight", 0.0),
                            effort = one.optString("effort", "")
                        )
                    )
                }
                out.add(
                    HistorySession(
                        date = log.optString("date", ""),
                        session = log.optString("session", ""),
                        unit = log.optString("unit", ""),
                        minutes = log.optInt("minutes", 0),
                        lifts = lifts
                    )
                )
            }
        } catch (e: Exception) {
            // Offline: the screen keeps whatever it already had.
        }
        out
    }

    /** Plain check that the token works and the repo is reachable. */
    suspend fun test() {
        if (!hasToken) {
            note("no token yet")
            return
        }
        withContext(Dispatchers.IO) {
            try {
                val c = request(api(), "GET", null)
                val code = c.responseCode
                if (code == 200) {
                    val text = c.inputStream.bufferedReader().use { it.readText() }
                    c.inputStream.close()
                    val names = runCatching { JSONArray(text) }.getOrNull()
                    var has = false
                    if (names != null) for (i in 0 until names.length()) {
                        if (names.getJSONObject(i).optString("name") == "Sources") has = true
                    }
                    note(if (has) "connected, Gain repo found" else "connected, but that is not Gain")
                } else {
                    note("check failed, code $code")
                }
            } catch (e: Exception) {
                note("check failed, no network")
            }
        }
    }
}
