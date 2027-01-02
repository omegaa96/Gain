package com.jeremias.gain

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.util.Locale

/** One logged lift, as it came back out of the log. */
data class HistoryLift(
    val name: String,
    val planned: Int,
    val done: Int,
    val weight: Double,
    val effort: String
)

/** One finished session, from whichever phone did it. */
data class HistorySession(
    val date: String,
    val session: String,
    val unit: String,
    val minutes: Int,
    val lifts: List<HistoryLift>
) {
    val worked: Int get() = lifts.count { it.done > 0 }
    val best: HistoryLift? get() = lifts.filter { it.done > 0 }.maxByOrNull { it.weight }
}

private fun number(v: Double): String =
    if (v == v.toInt().toDouble()) v.toInt().toString() else String.format(Locale.US, "%.1f", v)

/**
 * The log, read off the repo. Every finished session from either phone, newest first,
 * one tap opens a session. Read-only on purpose: to correct one, finish it again and the
 * push replaces the file.
 */
@Composable
fun HistoryScreen(sessions: List<HistorySession>, loading: Boolean, onBack: () -> Unit) {
    var open by remember { mutableStateOf<String?>(null) }
    Column(modifier = Modifier.fillMaxSize().background(Paper)) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 14.dp, bottom = 8.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text("LOG", color = Lav, fontSize = 10.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.width(8.dp))
            Text("${sessions.size} sessions", color = Soft, fontSize = 11.sp)
            Spacer(Modifier.weight(1f))
            Text("close", color = Soft, fontSize = 13.sp, modifier = Modifier.clickable { onBack() })
        }
        Column(
            modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp)
        ) {
            if (loading && sessions.isEmpty()) {
                Text("reading the log...", color = Soft, fontSize = 13.sp)
            }
            if (!loading && sessions.isEmpty()) {
                Text(
                    "Nothing in the log yet. Finish a session on either phone and it lands here.",
                    color = Soft, fontSize = 13.sp
                )
            }
            for (s in sessions) {
                val key = s.date + "|" + s.session
                val showing = open == key
                Column(
                    modifier = Modifier.fillMaxWidth()
                        .padding(vertical = 9.dp)
                        .clickable { open = if (showing) null else key }
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(s.date, color = Ink, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                        Spacer(Modifier.width(8.dp))
                        Text(s.session, color = Lav, fontSize = 12.5.sp)
                        Spacer(Modifier.weight(1f))
                        val beat = s.best
                        Text(
                            if (beat == null) "${s.worked}/${s.lifts.size}"
                            else number(beat.weight) + " " + s.unit + "  " + s.worked + "/" + s.lifts.size,
                            color = Soft, fontSize = 11.sp
                        )
                    }
                    if (showing) {
                        Spacer(Modifier.height(7.dp))
                        for (l in s.lifts) {
                            Row(modifier = Modifier.fillMaxWidth().padding(vertical = 2.dp)) {
                                Text(l.name, color = Soft, fontSize = 12.sp)
                                Spacer(Modifier.weight(1f))
                                var line = "-"
                                if (l.done > 0) {
                                    line = l.done.toString() + "/" + l.planned
                                    if (l.weight > 0) line += "  " + number(l.weight) + " " + s.unit
                                    if (l.effort.isNotEmpty()) line += "  " + l.effort
                                }
                                Text(line, color = if (l.done > 0) Ink else Soft, fontSize = 12.sp)
                            }
                        }
                        if (s.minutes > 0) {
                            Text("${s.minutes} min", color = Soft, fontSize = 11.sp, modifier = Modifier.padding(top = 5.dp))
                        }
                    }
                }
                Box(Modifier.fillMaxWidth().height(1.dp).background(Lav.copy(alpha = 0.10f)))
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}
