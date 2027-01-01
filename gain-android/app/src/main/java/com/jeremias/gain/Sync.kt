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

/**
 * A finished session goes up to the same repo the iPhone writes to, so the two
 * phones build one history instead of two.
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
        payload.put("message", "session $stamp ${log.session}")
        payload.put("content", Base64.encodeToString(jsonOf(log).toString().toByteArray(), Base64.NO_WRAP))
        payload.put("branch", branch)

        withContext(Dispatchers.IO) {
            try {
                val c = request(api() + "/" + path, "PUT", payload.toString().toByteArray())
                val code = c.responseCode
                c.inputStream?.close()
                when (code) {
                    200, 201 -> {
                        note("sent $stamp ${log.session}")
                        appendRow(log, stamp)
                    }
                    401, 403 -> note("token rejected")
                    422 -> note("already sent for today")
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
        var rows = mutableListOf<String>()
        var existing: String? = null

        try {
            val get = request(api() + "/" + path, "GET", null)
            if (get.responseCode == 200) {
                val text = get.inputStream.bufferedReader().use { it.readText() }
                get.inputStream.close()
                val object0 = JSONObject(text)
                existing = object0.optString("sha", "")
                val encoded = object0.optString("content", "")
                if (encoded.isNotEmpty()) {
                    val raw = String(Base64.decode(encoded.replace("\n", ""), Base64.DEFAULT))
                    val old = runCatching { JSONArray(raw) }.getOrNull()
                    if (old != null) for (i in 0 until old.length()) rows.add(old.getJSONObject(i).toString())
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
        rows.add(row.toString())
        if (rows.size > 60) rows = rows.subList(rows.size - 60, rows.size).toMutableList()

        val array = JSONArray()
        for (r in rows) array.put(JSONObject(r))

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
