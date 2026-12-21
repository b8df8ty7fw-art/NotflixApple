package com.pinceflix.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.pinceflix.app.data.*
import com.pinceflix.app.store.AppState
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch

@Composable
fun DetailScreen(appState: AppState, preview: MetaPreview, autoResumeEpId: String? = null) {
    var detail by remember(preview.uniqueKey) { mutableStateOf<MetaDetail?>(null) }
    var isLoading by remember(preview.uniqueKey) { mutableStateOf(true) }
    var streams by remember(preview.uniqueKey) { mutableStateOf<List<StremioStream>>(emptyList()) }
    var subtitles by remember(preview.uniqueKey) { mutableStateOf<List<StremioSubtitle>>(emptyList()) }
    var selectedSeason by remember(preview.uniqueKey) { mutableIntStateOf(1) }
    var selectedEpisodeId by remember(preview.uniqueKey) { mutableStateOf<String?>(autoResumeEpId) }
    var showSources by remember(preview.uniqueKey) { mutableStateOf(false) }
    var pendingAutoLaunch by remember(preview.uniqueKey) { mutableStateOf(false) }

    val scope = rememberCoroutineScope()
    val playFocusRequester = remember { FocusRequester() }

    val allEpisodes = remember(detail) {
        (detail?.videos ?: emptyList()).sortedWith(compareBy<VideoEpisode>({ it.season ?: 999 }, { it.episode ?: 999 }))
    }
    val seasons = remember(allEpisodes) {
        allEpisodes.mapNotNull { it.season }.distinct().sorted()
    }
    val seasonEpisodes = remember(allEpisodes, selectedSeason) {
        allEpisodes.filter { (it.season ?: 1) == selectedSeason }
    }
    val currentEpObj = remember(allEpisodes, selectedEpisodeId) {
        allEpisodes.firstOrNull { it.id == selectedEpisodeId }
    }
    val resumeSeconds = remember(appState.watchHistory, preview.uniqueKey, selectedEpisodeId, detail?.streamId) {
        val altIds = listOfNotNull(detail?.streamId?.takeIf { it.isNotBlank() && it != preview.id })
        appState.savedPositionSeconds(preview.uniqueKey, selectedEpisodeId, altIds, detail?.name ?: preview.name)
    }

    fun launchPlayer(startIdx: Int, resume: Boolean) {
        if (streams.isEmpty()) return
        val safeIdx = startIdx.coerceIn(0, streams.lastIndex)
        val enriched = detail?.toPreview() ?: preview
        val title = if (currentEpObj != null) "${enriched.name} — ${currentEpObj.displayTitle}" else enriched.name
        appState.activePlayback = PlaybackRequest(
            preview = enriched,
            streams = streams,
            startIndex = safeIdx,
            subtitles = subtitles,
            selectedSubtitle = subtitles.firstOrNull { it.isFrench } ?: subtitles.firstOrNull(),
            title = title,
            episodeId = selectedEpisodeId,
            episodeTitle = currentEpObj?.displayTitle,
            allEpisodes = allEpisodes,
            startAtSeconds = if (resume) resumeSeconds else 0.0,
            canonicalContentId = detail?.streamId?.takeIf { it.startsWith("tt") }
        )
    }

    suspend fun loadStreamsFor(targetId: String, season: Int?, episode: Int?, autoPlayNow: Boolean) {
        val base = appState.activeBaseURL ?: return
        isLoading = true
        val candidates = mutableListOf(targetId)
        val streamBase = detail?.streamId
        if (!streamBase.isNullOrBlank() && season != null && episode != null) {
            val alt = "$streamBase:$season:$episode"
            if (!candidates.contains(alt)) candidates.add(alt)
        } else if (!streamBase.isNullOrBlank() && !candidates.contains(streamBase)) {
            candidates.add(streamBase)
        }
        var foundStreams = emptyList<StremioStream>()
        var foundSubs = emptyList<StremioSubtitle>()
        for (cid in candidates) {
            val pair = coroutineScope {
                val s = async { StremioClient.fetchStreams(base, preview.type, cid) }
                val sub = async { StremioClient.fetchSubtitles(base, preview.type, cid) }
                s.await() to sub.await()
            }
            if (foundSubs.isEmpty() && pair.second.isNotEmpty()) foundSubs = pair.second
            if (pair.first.isNotEmpty()) { foundStreams = pair.first; break }
        }
        streams = foundStreams
        subtitles = foundSubs
        isLoading = false
        if ((autoPlayNow || pendingAutoLaunch) && foundStreams.isNotEmpty()) {
            pendingAutoLaunch = false
            val bestIdx = StremioClient.pickPreferredStreamIndex(foundStreams, appState.playbackLanguageMode)
            launchPlayer(bestIdx, resume = resumeSeconds >= 5.0)
        }
    }

    LaunchedEffect(preview.uniqueKey) {
        try { playFocusRequester.requestFocus() } catch (_: Exception) {}
        launch { appState.refreshWatchProgressQuick() }
        val base = appState.activeBaseURL
        isLoading = true
        val raw = StremioClient.fetchMeta(base, preview.type, preview.id)
            ?: MetaDetail(preview.id, preview.type, preview.name, preview.poster, preview.background, preview.description, preview.releaseInfo, preview.imdbRating, preview.genres)
        val enriched = StremioClient.enrichFrench(base, raw, appState.effectiveTmdbApiKey)
        detail = enriched

        val vids = enriched.videos.sortedWith(compareBy<VideoEpisode>({ it.season ?: 999 }, { it.episode ?: 999 }))
        if (vids.isNotEmpty()) {
            val resSE = AppState.parseSE(autoResumeEpId)
            val matched = if (autoResumeEpId != null) {
                vids.firstOrNull { it.id == autoResumeEpId }
                    ?: resSE?.let { (s, e) -> vids.firstOrNull { it.season == s && it.episode == e } }
            } else null
            val chosen = matched ?: vids.firstOrNull { (it.season ?: 0) > 0 } ?: vids.first()
            selectedSeason = chosen.season ?: 1
            selectedEpisodeId = chosen.id
            loadStreamsFor(chosen.id, chosen.season, chosen.episode, autoPlayNow = false)
        } else {
            selectedEpisodeId = null
            loadStreamsFor(enriched.streamId, null, null, autoPlayNow = false)
        }
    }

    val displayMeta = detail?.toPreview() ?: preview
    val playLabel = when {
        pendingAutoLaunch && streams.isEmpty() -> "Lancement..."
        resumeSeconds >= 5.0 -> "Reprendre (${formatShortMinSec(resumeSeconds)})"
        currentEpObj != null -> "Lecture ${currentEpObj.displayTitle.substringBefore(" •")}"
        else -> "Lecture"
    }

    val hPad = if (appState.isTV) 48.dp else 16.dp

    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xFF0B0B10)),
        contentPadding = PaddingValues(bottom = 48.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        // Billboard supérieur
        item {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(if (appState.isTV) 430.dp else 290.dp)
            ) {
                AsyncImage(
                    model = displayMeta.background ?: displayMeta.poster,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize()
                )
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(
                            Brush.verticalGradient(
                                listOf(Color.Black.copy(alpha = 0.45f), Color.Transparent, Color(0xFF0B0B10))
                            )
                        )
                )
                IconButton(
                    onClick = { appState.closeDetail() },
                    modifier = Modifier
                        .align(Alignment.TopStart)
                        .padding(16.dp)
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.65f))
                ) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Retour", tint = Color.White)
                }

                Column(
                    modifier = Modifier
                        .align(Alignment.BottomStart)
                        .padding(horizontal = hPad, vertical = 16.dp)
                ) {
                    Text(
                        displayMeta.name,
                        color = Color.White,
                        fontSize = if (appState.isTV) 36.sp else 24.sp,
                        fontWeight = FontWeight.Black,
                        maxLines = 2
                    )
                    Spacer(Modifier.height(6.dp))
                    Text(
                        listOfNotNull(
                            displayMeta.imdbRating?.let { "★ $it" },
                            displayMeta.releaseInfo,
                            displayMeta.genres.take(3).joinToString(" • ").takeIf { it.isNotBlank() }
                        ).joinToString("  •  "),
                        color = Color.White.copy(alpha = 0.8f),
                        fontSize = 13.sp
                    )
                }
            }
        }

        // Boutons d'action (Lecture blanc focalisé en 1er + Ma liste + J'aime + Pas aimé + Sources)
        item {
            Column(
                modifier = Modifier.padding(horizontal = hPad),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Button(
                        onClick = {
                            if (streams.isNotEmpty()) {
                                val bestIdx = StremioClient.pickPreferredStreamIndex(streams, appState.playbackLanguageMode)
                                launchPlayer(bestIdx, resume = resumeSeconds >= 5.0)
                            } else {
                                pendingAutoLaunch = true
                                scope.launch {
                                    loadStreamsFor(
                                        selectedEpisodeId ?: detail?.streamId ?: preview.id,
                                        currentEpObj?.season,
                                        currentEpObj?.episode,
                                        autoPlayNow = true
                                    )
                                }
                            }
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = Color.Black),
                        modifier = Modifier.focusRequester(playFocusRequester)
                    ) {
                        Icon(Icons.Default.PlayArrow, contentDescription = null)
                        Spacer(Modifier.width(4.dp))
                        Text(playLabel, fontWeight = FontWeight.Bold)
                    }

                    OutlinedButton(onClick = { appState.toggleFavorite(displayMeta) }) {
                        Text(if (appState.isFavorite(displayMeta)) "✓ Ma liste" else "+ Ma liste", color = Color.White)
                    }

                    IconButton(
                        onClick = { appState.setRating(ContentRating.LIKED, displayMeta) },
                        modifier = Modifier.clip(CircleShape).background(if (appState.isLiked(displayMeta)) Color(0xFF16A34A) else Color.White.copy(alpha = 0.14f))
                    ) {
                        Icon(Icons.Default.ThumbUp, contentDescription = "J'aime ce titre", tint = Color.White)
                    }

                    IconButton(
                        onClick = { appState.setRating(ContentRating.DISLIKED, displayMeta) },
                        modifier = Modifier.clip(CircleShape).background(if (appState.isDisliked(displayMeta)) Color(0xFFDC2626) else Color.White.copy(alpha = 0.14f))
                    ) {
                        Icon(Icons.Default.ThumbDown, contentDescription = "Je n'aime pas ce titre", tint = Color.White)
                    }

                    OutlinedButton(onClick = { showSources = !showSources }) {
                        Text("Sources (${streams.size})", color = Color.White)
                    }
                }

                if (!displayMeta.description.isNullOrBlank()) {
                    Text(
                        displayMeta.description,
                        color = Color.White.copy(alpha = 0.86f),
                        fontSize = if (appState.isTV) 15.sp else 14.sp,
                        lineHeight = 20.sp
                    )
                }

                if (isLoading && streams.isEmpty()) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp, color = Color(0xFFE50914))
                        Text("Recherche des flux AIOStreams...", color = Color.White.copy(alpha = 0.7f), fontSize = 13.sp)
                    }
                }
            }
        }

        // Liste manuelle des sources si ouverte
        if (showSources && streams.isNotEmpty()) {
            item {
                Column(
                    modifier = Modifier.padding(horizontal = hPad),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text("Sources disponibles (${streams.size})", color = Color.White, fontWeight = FontWeight.Bold)
                    streams.take(12).forEachIndexed { idx, st ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .background(Color(0xFF171722))
                                .clickable { launchPlayer(idx, resume = resumeSeconds >= 5.0) }
                                .focusable()
                                .padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(Modifier.weight(1f)) {
                                Text("#${idx + 1} • ${st.displayName}", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                                if (st.displayDetails.isNotBlank()) {
                                    Text(st.displayDetails, color = Color.White.copy(alpha = 0.68f), fontSize = 12.sp, maxLines = 2)
                                }
                            }
                            Icon(Icons.Default.PlayCircle, contentDescription = null, tint = Color(0xFFE50914))
                        }
                    }
                }
            }
        }

        // Saisons & Épisodes
        if (seasons.isNotEmpty()) {
            item {
                LazyRow(
                    contentPadding = PaddingValues(horizontal = hPad),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    items(seasons) { s ->
                        FilterChip(
                            selected = selectedSeason == s,
                            onClick = { selectedSeason = s },
                            label = { Text(if (s == 0) "Spéciaux" else "Saison $s") }
                        )
                    }
                }
            }

            items(seasonEpisodes, key = { it.id }) { ep ->
                val isSelected = ep.id == selectedEpisodeId
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = hPad)
                        .clip(RoundedCornerShape(12.dp))
                        .background(if (isSelected) Color(0xFF261218) else Color(0xFF14141D))
                        .clickable {
                            selectedEpisodeId = ep.id
                            scope.launch {
                                loadStreamsFor(ep.id, ep.season, ep.episode, autoPlayNow = appState.autoPlayFirstStream)
                            }
                        }
                        .focusable()
                        .padding(12.dp),
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    AsyncImage(
                        model = ep.thumbnail ?: displayMeta.background ?: displayMeta.poster,
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .width(if (appState.isTV) 180.dp else 120.dp)
                            .height(if (appState.isTV) 102.dp else 68.dp)
                            .clip(RoundedCornerShape(8.dp))
                    )
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(
                            ep.displayTitle,
                            color = if (isSelected) Color(0xFFE50914) else Color.White,
                            fontWeight = FontWeight.Bold,
                            fontSize = if (appState.isTV) 16.sp else 14.sp,
                            maxLines = 2
                        )
                        if (!ep.overview.isNullOrBlank()) {
                            Text(
                                ep.overview,
                                color = Color.White.copy(alpha = 0.7f),
                                fontSize = 12.sp,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                    Icon(Icons.Default.PlayArrow, contentDescription = "Lire", tint = Color.White)
                }
            }
        }
    }
}

private fun formatShortMinSec(sec: Double): String {
    val total = sec.toInt().coerceAtLeast(0)
    return "%d:%02d".format(total / 60, total % 60)
}
