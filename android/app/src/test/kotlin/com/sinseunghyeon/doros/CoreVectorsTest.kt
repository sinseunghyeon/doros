package com.sinseunghyeon.doros

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

class CoreVectorsTest {
    private fun loadVectors(): JSONObject {
        val candidates = listOf(
            File("../../test/fixtures/time_dday_vectors.json"),
            File("test/fixtures/time_dday_vectors.json"),
        )
        val file = candidates.firstOrNull { it.exists() }
            ?: error("Could not locate test/fixtures/time_dday_vectors.json from ${File(".").absolutePath}")
        return JSONObject(file.readText())
    }

    @Test
    fun zonesClampMatchesSharedVectors() {
        val cases = loadVectors().getJSONArray("zones_clamp")
        for (i in 0 until cases.length()) {
            val row = cases.getJSONObject(i)
            val input = row.getInt("input")
            val expected = row.getInt("expected")
            assertEquals("input=$input", expected, Zones.clamp(input))
        }
    }

    @Test
    fun zonesLabelMatchesSharedVectors() {
        val cases = loadVectors().getJSONArray("zones_label")
        for (i in 0 until cases.length()) {
            val row = cases.getJSONObject(i)
            val input = row.getInt("input")
            val expected = row.getString("expected")
            assertEquals("input=$input", expected, Zones.label(input))
        }
    }

    @Test
    fun zonesZoneIdMatchesSharedVectors() {
        val cases = loadVectors().getJSONArray("zones_zoneId")
        for (i in 0 until cases.length()) {
            val row = cases.getJSONObject(i)
            val input = row.getInt("input")
            val expected = if (row.isNull("expected")) null else row.getString("expected")
            assertEquals("input=$input", expected, Zones.zoneId(input))
        }
    }

    @Test
    fun zonesDisplayZoneIdMatchesSharedVectors() {
        val cases = loadVectors().getJSONArray("zones_displayZoneId")
        for (i in 0 until cases.length()) {
            val row = cases.getJSONObject(i)
            val input = row.getInt("input")
            val expected = row.getString("expected")
            assertEquals("input=$input", expected, Zones.displayZoneId(input))
        }
    }

    @Test
    fun ddayDaysLeftMatchesSharedVectors() {
        val cases = loadVectors().getJSONArray("dday_daysLeft")
        for (i in 0 until cases.length()) {
            val row = cases.getJSONObject(i)
            val date = row.getString("date")
            val offsetMin = row.getInt("offsetMin")
            val nowMs = row.getLong("nowMs")
            val expected = if (row.isNull("expected")) null else row.getLong("expected")
            assertEquals("row=$row", expected, Dday.daysLeft(date, offsetMin, nowMs))
        }
    }

    @Test
    fun ddayLabelMatchesSharedVectors() {
        val cases = loadVectors().getJSONArray("dday_label")
        for (i in 0 until cases.length()) {
            val row = cases.getJSONObject(i)
            val days = row.getLong("days")
            val expected = row.getString("expected")
            assertEquals("days=$days", expected, Dday.label(days))
        }
    }

    @Test
    fun ddayNextMidnightMsMatchesSharedVectors() {
        val cases = loadVectors().getJSONArray("dday_nextMidnightMs")
        for (i in 0 until cases.length()) {
            val row = cases.getJSONObject(i)
            val offsetMin = row.getInt("offsetMin")
            val nowMs = row.getLong("nowMs")
            val expected = row.getLong("expected")
            assertEquals("row=$row", expected, Dday.nextMidnightMs(offsetMin, nowMs))
        }
    }
}
