package com.jeremias.pantry

import org.json.JSONObject
import kotlin.math.floor

data class Ingredient(
    val name: String,
    val qty: Double,
    val unit: String,
    val aisle: String
) {
    val label: String
        get() {
            val n = if (qty == floor(qty)) qty.toInt().toString() else qty.toString()
            return if (unit == "each") n else "$n $unit"
        }

    val id: String get() = "$name|$unit|$aisle"
}

data class Recipe(
    val id: String,
    val name: String,
    val serves: Int,
    val ingredients: List<Ingredient>,
    val steps: List<String>
)

object PantryJson {
    fun recipes(text: String): List<Recipe> {
        val out = mutableListOf<Recipe>()
        val root = JSONObject(text)
        val arr = root.optJSONArray("recipes") ?: return out
        for (i in 0 until arr.length()) {
            val o = arr.getJSONObject(i)
            val ings = mutableListOf<Ingredient>()
            val ia = o.optJSONArray("ingredients")
            if (ia != null) {
                for (j in 0 until ia.length()) {
                    val g = ia.getJSONObject(j)
                    ings.add(
                        Ingredient(
                            g.getString("name"),
                            g.optDouble("qty", 0.0),
                            g.getString("unit"),
                            g.getString("aisle")
                        )
                    )
                }
            }
            val steps = mutableListOf<String>()
            val sa = o.optJSONArray("steps")
            if (sa != null) {
                for (j in 0 until sa.length()) steps.add(sa.getString(j))
            }
            out.add(Recipe(o.getString("id"), o.getString("name"), o.optInt("serves", 1), ings, steps))
        }
        return out
    }
}
