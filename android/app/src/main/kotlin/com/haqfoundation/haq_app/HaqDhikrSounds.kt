package com.haqfoundation.haq_app

import android.content.Context
import android.media.MediaMetadataRetriever
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest
import java.util.UUID

/** Personal cue recordings stay on this device, isolated by account. */
object HaqDhikrSounds {
    fun matches(row: JSONObject, purpose: String, kind: String?) = row.optString("purpose", "cue") == purpose &&
        (purpose == "cue" || row.optString("kind") == kind)
    private fun category(purpose: String, kind: String?) {
        require(purpose in listOf("cue", "recitation"))
        require(purpose != "recitation" || kind in listOf("morning", "evening", "sleep"))
    }
    private fun hash(scope: String) = MessageDigest.getInstance("SHA-256").digest(scope.toByteArray())
        .joinToString("") { "%02x".format(it) }.take(16)
    fun customId(scope: String, id: String) = Regex("dhikr-${hash(scope)}-[0-9a-f]{32}").matches(id)
    fun asset(kind: String, id: String): String? {
        if (kind !in listOf("morning", "evening", "sleep")) return null
        return when (id) {
            "default" -> "assets/prayer/reminders/dhikr-$kind.mp3"
            "shami" -> if (kind == "morning" || kind == "evening") "assets/prayer/reminders/dhikr-shami-$kind.wav" else null
            "light", "knock" -> "assets/prayer/reminders/pn-general/$id.wav"
            else -> null
        }
    }
    private fun folder(c: Context) = File(c.filesDir, "dhikr-sounds").apply { mkdirs() }
    private fun rows(c: Context, scope: String) = JSONArray(HaqReminders.prefs(c).getString("dhikr-sounds:${hash(scope)}", "[]") ?: "[]")
    private fun owner(c: Context, scope: String) { require(scope == HaqReminders.plan(c).optString("scope")) }
    fun library(c: Context, scope: String, purpose: String = "cue", kind: String? = null): List<Map<String, String>> {
        owner(c, scope); category(purpose, kind)
        val rows = rows(c, scope)
        return (0 until rows.length()).map { rows.getJSONObject(it) }.filter {
            matches(it, purpose, kind) && customId(scope, it.optString("id")) && File(folder(c), "${it.getString("id")}.mp3").isFile
        }.map { mapOf("id" to it.getString("id"), "name" to it.getString("name")) }
    }
    @Synchronized
    fun importRecording(c: Context, scope: String, path: String, name: String, purpose: String = "cue", kind: String? = null, restoreId: String? = null): Map<String, String> {
        owner(c, scope); category(purpose, kind)
        val rows = rows(c, scope)
        require(name.trim().length in 1..80)
        if (restoreId != null) {
            require(customId(scope, restoreId))
            for (index in 0 until rows.length()) {
                val row = rows.getJSONObject(index)
                if (row.optString("id") == restoreId && File(folder(c), "$restoreId.mp3").isFile) {
                    require(matches(row, purpose, kind))
                    return mapOf("id" to restoreId, "name" to row.getString("name"))
                }
            }
        }
        require(restoreId != null || rows.length() < 50)
        val source = File(path).canonicalFile
        val limit = if (purpose == "recitation") 104857600L else 20971520L
        require(source.path.startsWith(File(c.applicationInfo.dataDir).canonicalPath + File.separator) && source.isFile && source.length() in 1000..limit)
        val metadata = MediaMetadataRetriever()
        try { metadata.setDataSource(source.path); val duration = metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0
            require(duration > 0 && (purpose != "recitation" || duration <= 7200000L)) }
        finally { metadata.release() }
        val id = restoreId ?: "dhikr-${hash(scope)}-${UUID.randomUUID().toString().replace("-", "")}"
        val target = File(folder(c), "$id.mp3")
        val temp = File(folder(c), "$id.part")
        try {
            source.copyTo(temp, overwrite = false)
            check(temp.renameTo(target))
            val updated = JSONArray()
            for (index in 0 until rows.length()) {
                val row = rows.getJSONObject(index)
                if (row.optString("id") != id) updated.put(row)
            }
            updated.put(JSONObject().put("id", id).put("name", name.trim()).put("purpose", purpose).put("kind", kind ?: ""))
            check(HaqReminders.prefs(c).edit().putString("dhikr-sounds:${hash(scope)}", updated.toString()).commit())
        } catch (error: Exception) { target.delete(); throw error }
        finally { temp.delete() }
        return mapOf("id" to id, "name" to name.trim())
    }
    fun remove(c: Context, scope: String, id: String): Boolean {
        owner(c, scope); require(customId(scope, id))
        if (HaqReminders.jobs(HaqReminders.plan(c)).any { it.optString("dhikrSound") == id || it.optString("dhikrRecitation") == id }) return false
        val rows = rows(c, scope)
        val kept = JSONArray()
        for (index in 0 until rows.length()) if (rows.getJSONObject(index).getString("id") != id) kept.put(rows.getJSONObject(index))
        check(HaqReminders.prefs(c).edit().putString("dhikr-sounds:${hash(scope)}", kept.toString()).commit())
        val file = File(folder(c), "$id.mp3")
        return !file.exists() || file.delete()
    }
    fun resolve(c: Context, scope: String, kind: String, id: String): File {
        require(asset(kind, "default") != null)
        if (customId(scope, id) && library(c, scope).any { it["id"] == id }) File(folder(c), "$id.mp3").let { if (it.isFile) return it }
        val relative = asset(kind, id) ?: asset(kind, "default")!!
        val target = File(folder(c), "bundled-${relative.substringAfterLast('/')}")
        if (!target.isFile) {
            val temp = File(folder(c), "${target.name}.part")
            try {
                c.assets.open("flutter_assets/$relative").use { input -> temp.outputStream().use { input.copyTo(it) } }
                check(temp.renameTo(target))
            } finally { temp.delete() }
        }
        return target
    }

    fun readingFiles(c: Context, scope: String, kind: String, id: String, publishedIds: JSONArray? = null): List<File> {
        owner(c, scope); category("recitation", kind)
        if (customId(scope, id) && library(c, scope, "recitation", kind).any { it["id"] == id }) {
            return listOf(File(folder(c), "$id.mp3"))
        }
        val manifest = c.assets.open("flutter_assets/assets/prayer/reminders/dhikr-playlists.json").bufferedReader().use { JSONObject(it.readText()) }
        val ids = if (publishedIds == null) HaqDhikrRules.recordings(manifest, kind) else
            (0 until publishedIds.length()).map { publishedIds.getString(it) }.filter {
                Regex("hisn-api-[0-9]{3}").matches(it) && manifest.getJSONObject("recordings").has(it)
            }
        return ids.map { recordingId ->
            val recording = File(c.filesDir, "adhan/dhikr-recordings-v1/$recordingId.mp3")
            check(recording.isFile)
            recording
        }
    }
}
