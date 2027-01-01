package com.jeremias.pantry

import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Card
import androidx.compose.material3.Checkbox
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Tab
import androidx.compose.material3.TabRow
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URL

private val Paper = Color(0xFFFAF8FF)
private val Ink = Color(0xFF2B2340)
private val Lav = Color(0xFF7D5CF0)
private val Soft = Color(0xFF9C94B8)

private const val RemoteUrl = "https://raw.githubusercontent.com/omegaa96/Gain/main/pantry/recipes.json"

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            MaterialTheme {
                PantryScreen()
            }
        }
    }
}

private fun fetchRemote(): String? {
    var conn: HttpURLConnection? = null
    return try {
        conn = URL(RemoteUrl).openConnection() as HttpURLConnection
        conn.connectTimeout = 8000
        conn.readTimeout = 8000
        conn.inputStream.bufferedReader().use { it.readText() }
    } catch (e: Exception) {
        null
    } finally {
        conn?.disconnect()
    }
}

private fun aisleRank(aisle: String): Int = when (aisle) {
    "Meat" -> 0
    "Dairy" -> 1
    "Produce" -> 2
    "Dry goods" -> 3
    "Frozen" -> 4
    else -> 5
}

private fun save(prefs: SharedPreferences, key: String, values: Set<String>) {
    prefs.edit().putStringSet(key, values).apply()
}

@Composable
private fun PantryScreen() {
    val ctx = LocalContext.current
    val prefs = remember { ctx.getSharedPreferences("pantry", Context.MODE_PRIVATE) }

    var recipes by remember { mutableStateOf<List<Recipe>>(emptyList()) }
    var status by remember { mutableStateOf("built-in list") }
    var tab by remember { mutableStateOf(0) }
    var openId by remember { mutableStateOf<String?>(null) }
    var inHand by remember { mutableStateOf((prefs.getStringSet("inHand", emptySet()) ?: emptySet()).toMutableSet()) }
    var chosen by remember { mutableStateOf((prefs.getStringSet("chosen", emptySet()) ?: emptySet()).toMutableSet()) }
    var got by remember { mutableStateOf((prefs.getStringSet("got", emptySet()) ?: emptySet()).toMutableSet()) }

    LaunchedEffect(Unit) {
        val bundled = runCatching { PantryJson.recipes(ctx.assets.open("recipes.json").bufferedReader().use { it.readText() }) }
            .getOrDefault(emptyList())
        if (bundled.isNotEmpty()) recipes = bundled

        val remote = withContext(Dispatchers.IO) { fetchRemote() }
        if (remote != null) {
            val parsed = runCatching { PantryJson.recipes(remote) }.getOrDefault(emptyList())
            if (parsed.isNotEmpty()) {
                recipes = parsed
                status = "live from the repo"
            }
        }
    }

    val names = remember(recipes) {
        recipes.flatMap { it.ingredients }.map { it.name }.distinct().sortedBy { it.lowercase() }
    }

    val listItems = remember(chosen, recipes) {
        val merged = linkedMapOf<String, Ingredient>()
        for (r in recipes.filter { chosen.contains(it.id) }) {
            for (i in r.ingredients) {
                val k = i.name + "|" + i.unit
                val cur = merged[k]
                merged[k] = if (cur == null) i else Ingredient(cur.name, cur.qty + i.qty, cur.unit, cur.aisle)
            }
        }
        merged.values.sortedWith(compareBy({ aisleRank(it.aisle) }, { it.name }))
    }

    Column(modifier = Modifier.fillMaxSize().background(Paper)) {
        Column(modifier = Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 28.dp, bottom = 8.dp)) {
            Text("PANTRY", color = Lav, fontSize = 11.sp, fontWeight = FontWeight.Bold)
            Spacer(Modifier.height(2.dp))
            Text(title(tab, listItems.size), color = Ink, fontSize = 26.sp, fontWeight = FontWeight.SemiBold)
            Text(status, color = Soft, fontSize = 12.sp)
        }

        TabRow(selectedTabIndex = tab, containerColor = Paper, contentColor = Lav) {
            listOf("Recipes", "Kitchen", "List").forEachIndexed { idx, label ->
                Tab(selected = tab == idx, onClick = { tab = idx }) {
                    Text(label, modifier = Modifier.padding(vertical = 12.dp), color = if (tab == idx) Lav else Soft, fontWeight = FontWeight.Medium)
                }
            }
        }

        when (tab) {
            0 -> LazyColumn(contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                items(recipes, key = { it.id }) { r ->
                    RecipeCard(
                        recipe = r,
                        open = openId == r.id,
                        onList = chosen.contains(r.id),
                        onOpen = { openId = if (openId == r.id) null else r.id },
                        onToggleList = {
                            chosen = if (chosen.contains(r.id)) { chosen - r.id } else { chosen + r.id }.toMutableSet()
                            save(prefs, "chosen", chosen)
                        }
                    )
                }
            }
            1 -> LazyColumn(contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                items(names) { name ->
                    val key = name.lowercase()
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                        Checkbox(checked = inHand.contains(key), onCheckedChange = { on ->
                            inHand = if (on) (inHand + key).toMutableSet() else (inHand - key).toMutableSet()
                            save(prefs, "inHand", inHand)
                        })
                        Text(name, color = Ink, fontSize = 15.sp)
                    }
                }
            }
            else -> LazyColumn(contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                items(listItems, key = { it.id }) { item ->
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
                        Checkbox(checked = got.contains(item.id), onCheckedChange = { on ->
                            got = if (on) (got + item.id).toMutableSet() else (got - item.id).toMutableSet()
                            save(prefs, "got", got)
                        })
                        Text(item.name, color = if (got.contains(item.id)) Soft else Ink, fontSize = 15.sp)
                        Spacer(Modifier.width(6.dp))
                        Text(item.label, color = Soft, fontSize = 12.sp)
                    }
                }
            }
        }
    }
}

private fun title(tab: Int, count: Int): String = when (tab) {
    0 -> "The recipes"
    1 -> "What's in the kitchen"
    else -> if (count == 0) "The list" else "$count things to buy"
}

@Composable
private fun RecipeCard(
    recipe: Recipe,
    open: Boolean,
    onList: Boolean,
    onOpen: () -> Unit,
    onToggleList: () -> Unit
) {
    Card(modifier = Modifier.fillMaxWidth()) {
        Column(modifier = Modifier.fillMaxWidth().clickable { onOpen() }.padding(14.dp)) {
            Text(recipe.name, color = Ink, fontSize = 17.sp, fontWeight = FontWeight.SemiBold)
            Text(recipe.ingredients.size.toString() + " things, serves " + recipe.serves, color = Soft, fontSize = 12.sp)
            if (open) {
                Spacer(Modifier.height(8.dp))
                recipe.ingredients.forEach { i ->
                    Text("- " + i.name + " " + i.label, color = Ink, fontSize = 14.sp)
                }
                Spacer(Modifier.height(8.dp))
                recipe.steps.forEachIndexed { n, s ->
                    Text((n + 1).toString() + ". " + s, color = Ink, fontSize = 14.sp)
                }
                Spacer(Modifier.height(10.dp))
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.clickable { onToggleList() }) {
                    Checkbox(checked = onList, onCheckedChange = { onToggleList() })
                    Text(if (onList) "On the list" else "Put it on the list", color = Lav, fontSize = 14.sp, fontWeight = FontWeight.Medium)
                }
            }
        }
    }
}
