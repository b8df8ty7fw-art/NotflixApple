package com.pinceflix.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.pinceflix.app.data.CalendarEntry
import com.pinceflix.app.data.MetaPreview
import com.pinceflix.app.data.StremioClient
import com.pinceflix.app.store.AppState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import java.net.URLEncoder
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlin.math.roundToInt

object CalendarService {
    private const val PUBLIC_TMDB_FR = "https://tmdb.elfhosted.com/%7B%22language%22%3A%22fr-FR%22%7D"

    private fun getString(url: String): String? {
        return try {
            val req = Request.Builder()
                .url(url)
                .header("User-Agent", "Pinceflix-Android/3.60.0")
                .build()
            StremioClient.http.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return null
                resp.body?.string()
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun todayMidnightMs(): Long {
        val cal = Calendar.getInstance()
        cal.set(Calendar.HOUR_OF_DAY, 0)
        cal.set(Calendar.MINUTE, 0)
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)
        return cal.timeInMillis
    }

    fun parseIsoDateToMs(iso: String?): Long {
        val clean = iso?.trim()?.take(10) ?: return 0L
        if (!Regex("^\\d{4}-\\d{2}-\\d{2}$").matches(clean)) return 0L
        return try {
            val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            fmt.timeZone = TimeZone.getDefault()
            fmt.parse(clean)?.time ?: 0L
        } catch (_: Exception) {
            0L
        }
    }

    fun formatFrenchDateHeader(iso: String): String {
        val ms = parseIsoDateToMs(iso)
        if (ms <= 0L) return iso
        val today = todayMidnightMs()
        val diffDays = ((ms - today).toDouble() / 86_400_000.0).roundToInt()
        val full = SimpleDateFormat("EEEE d MMMM yyyy", Locale.FRANCE).format(Date(ms))
            .replaceFirstChar { it.uppercase(Locale.FRANCE) }
        return when (diffDays) {
            0 -> "Aujourd'hui • $full"
            1 -> "Demain • $full"
            -1 -> "Hier • $full"
            else -> full
        }
    }

    fun countdownLabel(iso: String): String {
        val ms = parseIsoDateToMs(iso)
        if (ms <= 0L) return ""
        val diffDays = ((ms - todayMidnightMs()).toDouble() / 86_400_000.0).roundToInt()
        return when {
            diffDays == 0 -> "Aujourd'hui"
            diffDays == 1 -> "Demain"
            diffDays in 2..13 -> "Dans $diffDays jours"
            diffDays in 14..55 -> "Dans ${diffDays / 7} semaines"
            diffDays > 55 -> "Dans ${(diffDays / 30).coerceAtLeast(2)} mois"
            diffDays == -1 -> "Hier"
            else -> "Il y a ${-diffDays} j"
        }
    }

    private fun todayIso(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

    fun formatShortFrenchDate(iso: String): String {
        val ms = parseIsoDateToMs(iso)
        if (ms <= 0L) return iso
        return SimpleDateFormat("d MMM", Locale.FRANCE).format(Date(ms))
    }

    /** Convertit un ISO timestamp (ex. TVMaze airstamp ou released ISO) en heure locale FR (HH:mm). */
    private fun extractParisTimeFromIso(rawIso: String?): String? {
        val s = rawIso?.trim() ?: return null
        if (!s.contains("T")) return null
        val tPart = s.substringAfter("T")
        if (tPart.startsWith("00:00:00")) return null
        val patterns = listOf("yyyy-MM-dd'T'HH:mm:ssXXX", "yyyy-MM-dd'T'HH:mm:ss.SSSXXX", "yyyy-MM-dd'T'HH:mm:ss'Z'", "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'")
        for (pat in patterns) {
            try {
                val parser = SimpleDateFormat(pat, Locale.US)
                if (pat.endsWith("'Z'")) parser.timeZone = TimeZone.getTimeZone("UTC")
                val d = parser.parse(s) ?: continue
                val outFmt = SimpleDateFormat("HH:mm", Locale.FRANCE)
                outFmt.timeZone = TimeZone.getTimeZone("Europe/Paris")
                return outFmt.format(d)
            } catch (_: Exception) {}
        }
        val m = Regex("(\\d{2}:\\d{2})").find(tPart)
        return m?.groupValues?.getOrNull(1)?.takeIf { it != "00:00" }
    }

    /** Déduit l'horaire réel de sortie en France selon la chaîne/plateforme (TMDB networks ou langue/pays). */
    private fun inferSeriesAirTimeFr(networkNames: List<String>, origLang: String? = null, rawIso: String? = null): String {
        extractParisTimeFromIso(rawIso)?.let { return it }
        val joined = networkNames.joinToString(" ").lowercase()
        return when {
            joined.contains("hbo") || joined.contains("max") || joined.contains("amc") || joined.contains("showtime") || joined.contains("fx") || joined.contains("starz") -> "03:00"
            joined.contains("netflix") || joined.contains("prime") || joined.contains("amazon") || joined.contains("disney") || joined.contains("apple") || joined.contains("paramount") || joined.contains("hulu") -> "09:00"
            joined.contains("tf1") || joined.contains("france") || joined.contains("m6") || joined.contains("canal") || joined.contains("arte") || joined.contains("ocs") || joined.contains("w9") || joined.contains("tmc") -> "21:10"
            joined.contains("crunchyroll") || joined.contains("tokyo") || joined.contains("fuji") || joined.contains("mbs") || joined.contains("nhk") || origLang.equals("ja", true) -> "18:00"
            origLang.equals("ko", true) -> "16:00"
            origLang.equals("fr", true) -> "21:10"
            else -> "09:00"
        }
    }

    suspend fun loadCalendar(
        followedSeries: List<MetaPreview>,
        followedMovies: List<MetaPreview>,
        tmdbApiKey: String?,
        genreWeights: Map<String, Double> = emptyMap(),
        kidsMode: Boolean = false
    ): List<CalendarEntry> = withContext(Dispatchers.IO) {
        val todayMs = todayMidnightMs()
        val recentCutoffMs = todayMs - 7L * 86_400_000L
        val maxFutureMs = todayMs + 365L * 86_400_000L
        val followedIds = (followedSeries + followedMovies).map { it.id.substringBefore(":").lowercase() }.toSet()
        val followedNames = (followedSeries + followedMovies).map { it.name.trim().lowercase() }.toSet()
        val key = tmdbApiKey?.trim()?.takeIf { it.isNotEmpty() }

        val entries = mutableListOf<CalendarEntry>()
        val seenKeys = HashSet<String>()
        val lock = Any()

        fun isEntryRecommended(preview: MetaPreview, isFollowed: Boolean): Boolean {
            if (isFollowed) return true
            if (genreWeights.isEmpty()) return false
            val score = StremioClient.translateGenres(preview.genres).sumOf { g -> genreWeights[g.lowercase()] ?: 0.0 }
            return score >= 1.5
        }

        fun addEntry(e: CalendarEntry) {
            if (kidsMode && !StremioClient.isAllowedInKidsMode(e.preview)) return
            val ms = parseIsoDateToMs(e.dateIso)
            if (ms < recentCutoffMs || ms > maxFutureMs) return
            val enriched = if (e.isRecommended) e else e.copy(isRecommended = isEntryRecommended(e.preview, e.isFollowed))
            val dedup = "${enriched.kind}:${enriched.title.lowercase().trim()}:${enriched.dateIso}:${enriched.episodeCode ?: ""}"
            synchronized(lock) {
                if (seenKeys.add(dedup)) entries.add(enriched)
            }
        }

        coroutineScope {
            // 1) Épisodes à venir des SÉRIES SUIVIES (Historique + Ma liste)
            val followedJobs = followedSeries.distinctBy { it.id.substringBefore(":") }.take(14).map { ser ->
                async {
                    var found = false
                    val baseId = ser.id.substringBefore(":")
                    // 1a) TMDB API directe si clé profil configurée
                    if (key != null) {
                        val tid = resolveTmdbTvId(baseId, key)
                        if (tid != null) {
                            val txt = getString("https://api.themoviedb.org/3/tv/$tid?api_key=$key&language=fr-FR")
                            if (!txt.isNullOrBlank()) {
                                try {
                                    val obj = JSONObject(txt)
                                    val nxt = obj.optJSONObject("next_episode_to_air")
                                    val air = nxt?.optString("air_date")?.take(10)
                                    if (!air.isNullOrBlank() && parseIsoDateToMs(air) >= recentCutoffMs) {
                                        val sNum = nxt.optInt("season_number", 1)
                                        val eNum = nxt.optInt("episode_number", 1)
                                        val rawEpName = nxt.optString("name").trim()
                                        val epName = if (rawEpName.isNotEmpty() && StremioClient.needsFrenchTranslation(rawEpName)) {
                                            StremioClient.translateToFrench(rawEpName)
                                        } else rawEpName
                                        val rawOv = nxt.optString("overview").trim().ifBlank { obj.optString("overview").trim() }
                                        val ov = if (rawOv.isNotEmpty() && StremioClient.needsFrenchTranslation(rawOv)) {
                                            StremioClient.translateToFrench(rawOv)
                                        } else rawOv
                                        val poster = obj.optString("poster_path").takeIf { it.isNotBlank() }?.let { "https://image.tmdb.org/t/p/w500$it" } ?: ser.poster
                                        val code = "S%02dE%02d".format(sNum, eNum)
                                        val nets = mutableListOf<String>()
                                        obj.optJSONArray("networks")?.let { na -> for (ni in 0 until na.length()) na.optJSONObject(ni)?.optString("name")?.let(nets::add) }
                                        val origLang = obj.optString("original_language").takeIf { it.isNotBlank() }
                                        val airTime = inferSeriesAirTimeFr(nets, origLang, null)
                                        addEntry(
                                            CalendarEntry(
                                                id = "fep_${baseId}_$code",
                                                kind = "episode",
                                                dateIso = air,
                                                airTime = airTime,
                                                title = obj.optString("name").ifBlank { ser.name },
                                                subtitle = if (epName.isNotBlank()) "$code • $epName" else code,
                                                episodeCode = code,
                                                overview = ov.takeIf { it.isNotBlank() },
                                                poster = poster,
                                                isFollowed = true,
                                                isRecommended = true,
                                                preview = ser.copy(poster = poster ?: ser.poster)
                                            )
                                        )
                                        found = true
                                    }
                                } catch (_: Exception) {}
                            }
                        }
                    }

                    // 1b) Source gratuite TMDB FR (Elfhosted) — fonctionne sans aucune clé API !
                    if (!found && (baseId.startsWith("tt") || baseId.startsWith("tmdb:"))) {
                        val enc = URLEncoder.encode(baseId, "UTF-8").replace("+", "%20")
                        val txt = getString("$PUBLIC_TMDB_FR/meta/series/$enc.json")
                        if (!txt.isNullOrBlank()) {
                            try {
                                val meta = JSONObject(txt).optJSONObject("meta")
                                val videos = meta?.optJSONArray("videos")
                                if (videos != null) {
                                    val poster = meta.optString("poster").takeIf { it.startsWith("http") } ?: ser.poster
                                    val sName = meta.optString("name").ifBlank { ser.name }
                                    var addedCount = 0
                                    for (i in 0 until videos.length()) {
                                        val v = videos.optJSONObject(i) ?: continue
                                        val rel = v.optString("released").take(10)
                                        if (parseIsoDateToMs(rel) < recentCutoffMs) continue
                                        val sNum = v.optInt("season", 1)
                                        val eNum = v.optInt("episode", 1)
                                        if (sNum <= 0) continue
                                        val rawT = v.optString("title").ifBlank { v.optString("name") }.trim()
                                        val epT = if (rawT.isNotEmpty() && StremioClient.needsFrenchTranslation(rawT)) StremioClient.translateToFrench(rawT) else rawT
                                        val rawOv = v.optString("overview").trim()
                                        val ov = if (rawOv.isNotEmpty() && StremioClient.needsFrenchTranslation(rawOv)) StremioClient.translateToFrench(rawOv) else rawOv
                                        val code = "S%02dE%02d".format(sNum, eNum)
                                        val airTime = inferSeriesAirTimeFr(emptyList(), null, v.optString("released"))
                                        addEntry(
                                            CalendarEntry(
                                                id = "efep_${baseId}_${code}_$rel",
                                                kind = "episode",
                                                dateIso = rel,
                                                airTime = airTime,
                                                title = sName,
                                                subtitle = if (epT.isNotBlank()) "$code • $epT" else code,
                                                episodeCode = code,
                                                overview = ov.takeIf { it.isNotBlank() },
                                                poster = poster,
                                                isFollowed = true,
                                                isRecommended = true,
                                                preview = ser.copy(name = sName, poster = poster ?: ser.poster)
                                            )
                                        )
                                        found = true
                                        addedCount++
                                        if (addedCount >= 3) break
                                    }
                                }
                            } catch (_: Exception) {}
                        }
                    }

                    // 1c) Secours TVMaze gratuit par IMDb
                    if (!found && baseId.startsWith("tt")) {
                        val txt = getString("https://api.tvmaze.com/lookup/shows?imdb=$baseId&embed=nextepisode")
                        if (!txt.isNullOrBlank()) {
                            try {
                                val obj = JSONObject(txt)
                                val nxt = obj.optJSONObject("_embedded")?.optJSONObject("nextepisode")
                                val air = nxt?.optString("airdate")?.take(10)
                                if (!air.isNullOrBlank() && parseIsoDateToMs(air) >= recentCutoffMs) {
                                    val sNum = nxt.optInt("season", 1)
                                    val eNum = nxt.optInt("number", 1)
                                    val rawT = nxt.optString("name").trim()
                                    val epT = if (rawT.isNotEmpty() && StremioClient.needsFrenchTranslation(rawT)) StremioClient.translateToFrench(rawT) else rawT
                                    val code = "S%02dE%02d".format(sNum, eNum)
                                    val tvMazeTime = extractParisTimeFromIso(nxt.optString("airstamp"))
                                        ?: nxt.optString("airtime").takeIf { Regex("^\\d{2}:\\d{2}").matches(it) }
                                        ?: inferSeriesAirTimeFr(listOfNotNull(obj.optJSONObject("network")?.optString("name"), obj.optJSONObject("webChannel")?.optString("name")))
                                    addEntry(
                                        CalendarEntry(
                                            id = "tvm_${baseId}_$code",
                                            kind = "episode",
                                            dateIso = air,
                                            airTime = tvMazeTime,
                                            title = ser.name,
                                            subtitle = if (epT.isNotBlank()) "$code • $epT" else code,
                                            episodeCode = code,
                                            overview = null,
                                            poster = ser.poster,
                                            isFollowed = true,
                                            isRecommended = true,
                                            preview = ser
                                        )
                                    )
                                }
                            } catch (_: Exception) {}
                        }
                    }
                }
            }

            // 2) FILMS ANNONCÉS / SORTIES CINÉMA EN FRANCE
            val moviesJob = async {
                if (key != null) {
                    val urls = listOf(
                        "https://api.themoviedb.org/3/movie/upcoming?api_key=$key&language=fr-FR&region=FR&page=1",
                        "https://api.themoviedb.org/3/movie/upcoming?api_key=$key&language=fr-FR&region=FR&page=2",
                        "https://api.themoviedb.org/3/discover/movie?api_key=$key&language=fr-FR&region=FR&primary_release_date.gte=${todayIso()}&sort_by=popularity.desc&page=1"
                    )
                    urls.map { u ->
                        async {
                            val txt = getString(u) ?: return@async
                            try {
                                val arr = JSONObject(txt).optJSONArray("results") ?: return@async
                                for (i in 0 until arr.length()) {
                                    val o = arr.optJSONObject(i) ?: continue
                                    val rel = o.optString("release_date").take(10)
                                    if (parseIsoDateToMs(rel) < recentCutoffMs) continue
                                    val tid = o.optInt("id", 0)
                                    if (tid <= 0) continue
                                    val title = o.optString("title").trim().ifBlank { o.optString("original_title").trim() }
                                    if (title.isBlank()) continue
                                    val poster = o.optString("poster_path").takeIf { it.isNotBlank() }?.let { "https://image.tmdb.org/t/p/w500$it" }
                                    val bg = o.optString("backdrop_path").takeIf { it.isNotBlank() }?.let { "https://image.tmdb.org/t/p/w1280$it" }
                                    val rawOv = o.optString("overview").trim()
                                    val ov = if (rawOv.isNotEmpty() && StremioClient.needsFrenchTranslation(rawOv)) StremioClient.translateToFrench(rawOv) else rawOv
                                    val idStr = "tmdb:$tid"
                                    val isFol = idStr in followedIds || title.lowercase() in followedNames
                                    val prev = MetaPreview(
                                        id = idStr,
                                        type = "movie",
                                        name = title,
                                        poster = poster,
                                        background = bg,
                                        description = ov.takeIf { it.isNotBlank() },
                                        releaseInfo = rel.take(4)
                                    )
                                    addEntry(
                                        CalendarEntry(
                                            id = "mov_$tid",
                                            kind = "movie",
                                            dateIso = rel,
                                            title = title,
                                            subtitle = "Sortie cinéma en France",
                                            episodeCode = null,
                                            overview = ov.takeIf { it.isNotBlank() },
                                            poster = poster,
                                            isFollowed = isFol,
                                            preview = prev
                                        )
                                    )
                                }
                            } catch (_: Exception) {}
                        }
                    }.awaitAll()
                }

                // Secours gratuit TMDB Elfhosted FR (marche 100 % sans clé API !)
                if (entries.count { it.kind == "movie" } < 8) {
                    val yNow = Calendar.getInstance().get(Calendar.YEAR)
                    val catUrls = listOf(
                        "$PUBLIC_TMDB_FR/catalog/movie/tmdb.latest.json",
                        "$PUBLIC_TMDB_FR/catalog/movie/tmdb.year/genre=$yNow.json",
                        "$PUBLIC_TMDB_FR/catalog/movie/tmdb.year/genre=${yNow + 1}.json"
                    )
                    val candidates = mutableListOf<JSONObject>()
                    val seenCand = HashSet<String>()
                    catUrls.map { u -> async { getString(u) } }.awaitAll().forEach { txt ->
                        if (txt.isNullOrBlank()) return@forEach
                        try {
                            val metas = JSONObject(txt).optJSONArray("metas") ?: return@forEach
                            for (i in 0 until metas.length()) {
                                val m = metas.optJSONObject(i) ?: continue
                                val id = m.optString("id")
                                if (id.isBlank() || id == "tmdb:no-content" || !seenCand.add(id)) continue
                                candidates.add(m)
                            }
                        } catch (_: Exception) {}
                    }
                    candidates.take(22).map { cand ->
                        async {
                            val id = cand.optString("id")
                            val enc = URLEncoder.encode(id, "UTF-8").replace("+", "%20")
                            val mTxt = getString("$PUBLIC_TMDB_FR/meta/movie/$enc.json") ?: return@async
                            try {
                                val meta = JSONObject(mTxt).optJSONObject("meta") ?: return@async
                                val rel = meta.optString("released").take(10)
                                if (parseIsoDateToMs(rel) < recentCutoffMs) return@async
                                val title = meta.optString("name").trim()
                                if (title.isBlank()) return@async
                                val poster = meta.optString("poster").takeIf { it.startsWith("http") } ?: cand.optString("poster").takeIf { it.startsWith("http") }
                                val bg = meta.optString("background").takeIf { it.startsWith("http") }
                                val rawOv = meta.optString("description").trim()
                                val ov = if (rawOv.isNotEmpty() && StremioClient.needsFrenchTranslation(rawOv)) StremioClient.translateToFrench(rawOv) else rawOv
                                val imdb = meta.optString("imdb_id").takeIf { it.startsWith("tt") }
                                val finalId = imdb ?: id
                                val isFol = finalId.lowercase() in followedIds || id.lowercase() in followedIds || title.lowercase() in followedNames
                                val prev = MetaPreview(
                                    id = finalId,
                                    type = "movie",
                                    name = title,
                                    poster = poster,
                                    background = bg,
                                    description = ov.takeIf { it.isNotBlank() },
                                    releaseInfo = rel.take(4)
                                )
                                addEntry(
                                    CalendarEntry(
                                        id = "emov_$id",
                                        kind = "movie",
                                        dateIso = rel,
                                        title = title,
                                        subtitle = "Sortie cinéma",
                                        episodeCode = null,
                                        overview = ov.takeIf { it.isNotBlank() },
                                        poster = poster,
                                        isFollowed = isFol,
                                        preview = prev
                                    )
                                )
                            } catch (_: Exception) {}
                        }
                    }.awaitAll()
                }
            }

            // 3) Séries tendances / nouveautés avec prochains épisodes (complète les séries suivies)
            val trendingSeriesJob = async {
                val txt = getString("$PUBLIC_TMDB_FR/catalog/series/tmdb.latest.json")
                if (!txt.isNullOrBlank()) {
                    try {
                        val metas = JSONObject(txt).optJSONArray("metas") ?: JSONArray()
                        val list = (0 until minOf(metas.length(), 10)).mapNotNull { metas.optJSONObject(it) }
                        list.map { cand ->
                            async {
                                val id = cand.optString("id")
                                if (id.isBlank() || id == "tmdb:no-content") return@async
                                val enc = URLEncoder.encode(id, "UTF-8").replace("+", "%20")
                                val mTxt = getString("$PUBLIC_TMDB_FR/meta/series/$enc.json") ?: return@async
                                val meta = JSONObject(mTxt).optJSONObject("meta") ?: return@async
                                val videos = meta.optJSONArray("videos") ?: return@async
                                val sName = meta.optString("name").trim()
                                val poster = meta.optString("poster").takeIf { it.startsWith("http") } ?: cand.optString("poster").takeIf { it.startsWith("http") }
                                val imdb = meta.optString("imdb_id").takeIf { it.startsWith("tt") }
                                val finalId = imdb ?: id
                                val isFol = finalId.lowercase() in followedIds || id.lowercase() in followedIds || sName.lowercase() in followedNames
                                var added = 0
                                for (i in 0 until videos.length()) {
                                    val v = videos.optJSONObject(i) ?: continue
                                    val rel = v.optString("released").take(10)
                                    if (parseIsoDateToMs(rel) < todayMs) continue
                                    val sNum = v.optInt("season", 1)
                                    val eNum = v.optInt("episode", 1)
                                    if (sNum <= 0) continue
                                    val rawT = v.optString("title").ifBlank { v.optString("name") }.trim()
                                    val epT = if (rawT.isNotEmpty() && StremioClient.needsFrenchTranslation(rawT)) StremioClient.translateToFrench(rawT) else rawT
                                    val code = "S%02dE%02d".format(sNum, eNum)
                                    val prev = MetaPreview(
                                        id = finalId,
                                        type = "series",
                                        name = sName,
                                        poster = poster,
                                        background = meta.optString("background").takeIf { it.startsWith("http") },
                                        description = meta.optString("description").takeIf { it.isNotBlank() }
                                    )
                                    val airTime = inferSeriesAirTimeFr(emptyList(), null, v.optString("released"))
                                    addEntry(
                                        CalendarEntry(
                                            id = "tep_${id}_${code}_$rel",
                                            kind = "episode",
                                            dateIso = rel,
                                            airTime = airTime,
                                            title = sName,
                                            subtitle = if (epT.isNotBlank()) "$code • $epT" else code,
                                            episodeCode = code,
                                            overview = v.optString("overview").takeIf { it.isNotBlank() },
                                            poster = poster,
                                            isFollowed = isFol,
                                            preview = prev
                                        )
                                    )
                                    added++
                                    if (added >= 2) break
                                }
                            }
                        }.awaitAll()
                    } catch (_: Exception) {}
                }
            }

            followedJobs.awaitAll()
            moviesJob.await()
            trendingSeriesJob.await()
        }

        // Tri chronologique propre : dates à venir (>= aujourd'hui) d'abord par ordre croissant,
        // avec les séries suivies mises en avant pour une même date, puis sorties de la semaine passée en bas.
        entries.sortedWith(
            compareBy<CalendarEntry> { parseIsoDateToMs(it.dateIso) < todayMs }
                .thenBy { parseIsoDateToMs(it.dateIso) }
                .thenByDescending { it.isFollowed }
                .thenBy { it.title.lowercase() }
        )
    }

    private fun resolveTmdbTvId(baseId: String, apiKey: String): Int? {
        if (baseId.startsWith("tmdb:", true)) return baseId.drop(5).toIntOrNull()
        if (!baseId.startsWith("tt")) return null
        val txt = getString("https://api.themoviedb.org/3/find/$baseId?api_key=$apiKey&external_source=imdb_id&language=fr-FR") ?: return null
        return try {
            JSONObject(txt).optJSONArray("tv_results")?.optJSONObject(0)?.optInt("id")?.takeIf { it > 0 }
        } catch (_: Exception) {
            null
        }
    }
}

@Composable
fun CalendarScreen(appState: AppState) {
    val scope = rememberCoroutineScope()
    val hPad = if (appState.isTV) 42.dp else 16.dp
    var filter by remember { mutableStateOf("all") } // all | followed | episode | movie
    var menuItem by remember { mutableStateOf<MetaPreview?>(null) }

    LaunchedEffect(appState.activeProfileId) {
        if (appState.calendarEntries.isEmpty() && !appState.isLoadingCalendar) {
            appState.refreshCalendar()
        }
    }

    val all = appState.calendarEntries
    val followedCount = remember(all) { all.count { it.isFollowed } }
    val forYouCount = remember(all) { all.count { it.isRecommended } }
    val epCount = remember(all) { all.count { it.kind == "episode" } }
    val movCount = remember(all) { all.count { it.kind == "movie" } }

    val visible = remember(all, filter) {
        when (filter) {
            "followed" -> all.filter { it.isFollowed }
            "foryou" -> all.filter { it.isRecommended }
            "episode" -> all.filter { it.kind == "episode" }
            "movie" -> all.filter { it.kind == "movie" }
            else -> all
        }
    }

    val grouped = remember(visible) {
        visible.groupBy { it.dateIso }.entries.toList()
    }

    menuItem?.let { target ->
        PosterCardActionDialog(appState = appState, item = target, onDismiss = { menuItem = null })
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xFF0A0A0F))
            .padding(horizontal = hPad, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            modifier = Modifier.fillMaxWidth()
        ) {
            Column(Modifier.weight(1f)) {
                Text(
                    "Calendrier des sorties",
                    color = Color.White,
                    fontSize = if (appState.isTV) 26.sp else 21.sp,
                    fontWeight = FontWeight.Black
                )
                Text(
                    "Prochains épisodes de vos séries & sorties cinéma à venir",
                    color = Color.White.copy(alpha = 0.68f),
                    fontSize = 12.sp
                )
            }
            PinceflixFocusButton(
                text = if (appState.isLoadingCalendar) "Mise à jour..." else "Actualiser",
                icon = Icons.Default.Refresh,
                primary = false,
                onClick = { if (!appState.isLoadingCalendar) scope.launch { appState.refreshCalendar(force = true) } }
            )
        }

        // Filtres ergonomiques : Tout (fusion chronologique) | Mes suivis | Séries | Films au cinéma
        LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            item {
                PinceflixFocusPill(
                    text = "Tout (${all.size})",
                    icon = Icons.Default.CalendarMonth,
                    selected = filter == "all",
                    onClick = { filter = "all" },
                    fontSize = 13.sp,
                    horizontalPadding = 14.dp,
                    verticalPadding = 8.dp
                )
            }
            item {
                PinceflixFocusPill(
                    text = "Mes suivis ($followedCount)",
                    icon = Icons.Default.Star,
                    selected = filter == "followed",
                    accentColor = Color(0xFFCA8A04),
                    onClick = { filter = "followed" },
                    fontSize = 13.sp,
                    horizontalPadding = 14.dp,
                    verticalPadding = 8.dp
                )
            }
            item {
                PinceflixFocusPill(
                    text = "Pour vous ($forYouCount)",
                    icon = Icons.Default.AutoAwesome,
                    selected = filter == "foryou",
                    accentColor = Color(0xFF9333EA),
                    onClick = { filter = "foryou" },
                    fontSize = 13.sp,
                    horizontalPadding = 14.dp,
                    verticalPadding = 8.dp
                )
            }
            item {
                PinceflixFocusPill(
                    text = "Séries ($epCount)",
                    icon = Icons.Default.Tv,
                    selected = filter == "episode",
                    accentColor = Color(0xFF2563EB),
                    onClick = { filter = "episode" },
                    fontSize = 13.sp,
                    horizontalPadding = 14.dp,
                    verticalPadding = 8.dp
                )
            }
            item {
                PinceflixFocusPill(
                    text = "Films cinéma ($movCount)",
                    icon = Icons.Default.Movie,
                    selected = filter == "movie",
                    accentColor = Color(0xFF16A34A),
                    onClick = { filter = "movie" },
                    fontSize = 13.sp,
                    horizontalPadding = 14.dp,
                    verticalPadding = 8.dp
                )
            }
        }

        if (appState.isLoadingCalendar && all.isEmpty()) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    CircularProgressIndicator(color = Color(0xFFE50914))
                    Text("Chargement du calendrier des séries et sorties cinéma...", color = Color.White.copy(alpha = 0.78f))
                }
            }
        } else if (visible.isEmpty()) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Text(
                    when (filter) {
                        "followed" -> "Aucun prochain épisode ou sortie cinéma détecté pour vos séries/films suivis. Ajoutez vos séries en cours dans Ma liste pour les suivre ici !"
                        "episode" -> "Aucun épisode à venir trouvé pour le moment."
                        "movie" -> "Aucune sortie cinéma trouvée pour le moment."
                        else -> "Aucune sortie trouvée pour le moment."
                    },
                    color = Color.White.copy(alpha = 0.7f),
                    fontSize = 14.sp
                )
            }
        } else {
            LazyColumn(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(10.dp),
                contentPadding = PaddingValues(bottom = 36.dp)
            ) {
                grouped.forEach { (dateIso, dayItems) ->
                    item(key = "hdr_$dateIso") {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                            modifier = Modifier.padding(top = 8.dp, bottom = 2.dp)
                        ) {
                            Text(
                                CalendarService.formatFrenchDateHeader(dateIso),
                                color = Color.White,
                                fontWeight = FontWeight.Black,
                                fontSize = if (appState.isTV) 17.sp else 15.sp
                            )
                            val cd = CalendarService.countdownLabel(dateIso)
                            if (cd.isNotBlank()) {
                                Text(
                                    cd,
                                    color = Color(0xFFFCA5A5),
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(999.dp))
                                        .background(Color(0xFFE50914).copy(alpha = 0.22f))
                                        .padding(horizontal = 9.dp, vertical = 3.dp)
                                )
                            }
                        }
                    }

                    items(dayItems, key = { it.id }) { entry ->
                        CalendarEntryRow(
                            entry = entry,
                            isTV = appState.isTV,
                            onClick = { appState.openDetail(entry.preview) },
                            onLongClick = { menuItem = entry.preview }
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun CalendarEntryRow(
    entry: CalendarEntry,
    isTV: Boolean,
    onClick: () -> Unit,
    onLongClick: () -> Unit
) {
    val badgeBg = when {
        entry.isFollowed -> Color(0xFFE50914)
        entry.kind == "movie" -> Color(0xFF15803D)
        else -> Color(0xFF1D4ED8)
    }
    val badgeLabel = when {
        entry.isFollowed && entry.kind == "episode" -> "★ MA SÉRIE"
        entry.isFollowed && entry.kind == "movie" -> "★ MON FILM"
        entry.kind == "movie" -> "🎬 CINÉMA"
        else -> "📺 SÉRIE"
    }

    PinceflixFocusRow(
        onClick = onClick,
        onLongClick = onLongClick,
        unfocusedBg = Color(0xFF141522),
        shape = RoundedCornerShape(16.dp),
        contentPadding = PaddingValues(if (isTV) 14.dp else 10.dp),
        modifier = Modifier.fillMaxWidth()
    ) { isFocused ->
        Box(
            modifier = Modifier
                .size(width = if (isTV) 64.dp else 54.dp, height = if (isTV) 94.dp else 78.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(Color(0xFF222538))
        ) {
            if (!entry.poster.isNullOrBlank()) {
                AsyncImage(
                    model = entry.poster,
                    contentDescription = entry.title,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize()
                )
            } else {
                Icon(
                    if (entry.kind == "movie") Icons.Default.Movie else Icons.Default.Tv,
                    contentDescription = null,
                    tint = Color.White.copy(alpha = 0.5f),
                    modifier = Modifier.align(Alignment.Center)
                )
            }
        }
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    badgeLabel,
                    color = Color.White,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Black,
                    modifier = Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .background(badgeBg)
                        .padding(horizontal = 7.dp, vertical = 2.dp)
                )
                Text(
                    CalendarService.formatShortFrenchDate(entry.dateIso),
                    color = if (isFocused) Color(0xFF374151) else Color.White.copy(alpha = 0.78f),
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold
                )
                if (entry.kind == "episode" && !entry.airTime.isNullOrBlank()) {
                    Text(
                        "🕒 ${entry.airTime}",
                        color = if (isFocused) Color.Black else Color(0xFFFDE047),
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Black,
                        modifier = Modifier
                            .clip(RoundedCornerShape(6.dp))
                            .background(if (isFocused) Color(0xFFE5E7EB) else Color(0xFFFACC15).copy(alpha = 0.18f))
                            .padding(horizontal = 6.dp, vertical = 1.dp)
                    )
                }
                val rowCd = CalendarService.countdownLabel(entry.dateIso)
                if (rowCd.isNotBlank()) {
                    Text(
                        rowCd,
                        color = if (isFocused) Color(0xFFB91C1C) else Color(0xFFFCA5A5),
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold
                    )
                }
            }
            Text(
                entry.title,
                color = if (isFocused) Color.Black else Color.White,
                fontWeight = FontWeight.Black,
                fontSize = if (isTV) 16.sp else 14.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            if (!entry.subtitle.isNullOrBlank()) {
                Text(
                    entry.subtitle,
                    color = if (isFocused) Color(0xFF1F2937) else Color(0xFF93C5FD),
                    fontWeight = FontWeight.SemiBold,
                    fontSize = if (isTV) 13.sp else 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            if (!entry.overview.isNullOrBlank()) {
                Text(
                    entry.overview,
                    color = if (isFocused) Color(0xFF374151) else Color.White.copy(alpha = 0.72f),
                    fontSize = 12.sp,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}
