package com.pinceflix.app.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import coil.compose.AsyncImage
import com.pinceflix.app.data.TvChannelItem
import com.pinceflix.app.store.AppState
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
private fun rememberLiveClockText(): String {
    var clock by remember { mutableStateOf(SimpleDateFormat("HH:mm", Locale.FRANCE).format(Date())) }
    LaunchedEffect(Unit) {
        while (true) {
            delay(30_000L)
            clock = SimpleDateFormat("HH:mm", Locale.FRANCE).format(Date())
        }
    }
    return clock
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun TvFreeboxChannelCard(
    channel: TvChannelItem,
    displayNumber: Int,
    isFavorite: Boolean,
    isTV: Boolean,
    onClick: () -> Unit,
    onToggleFavorite: () -> Unit
) {
    val interactionSource = remember { MutableInteractionSource() }
    val interactionFocused by interactionSource.collectIsFocusedAsState()
    var rawFocused by remember { mutableStateOf(false) }
    val isFocused = rawFocused || interactionFocused
    val scale by animateFloatAsState(
        targetValue = if (isFocused) 1.05f else 1.0f,
        animationSpec = tween(durationMillis = 85),
        label = "tvChannelCardScale"
    )
    val shape = RoundedCornerShape(16.dp)
    val bgBrush = if (isFocused) {
        Brush.verticalGradient(listOf(Color.White, Color(0xFFF3F4F6)))
    } else {
        Brush.verticalGradient(listOf(Color(0xFF1B1C27), Color(0xFF12131B)))
    }
    val primaryText = if (isFocused) Color.Black else Color.White
    val secondaryText = if (isFocused) Color(0xFF374151) else Color.White.copy(alpha = 0.64f)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .height(if (isTV) 172.dp else 156.dp)
            .zIndex(if (isFocused) 12f else 0f)
            .scale(scale)
            .then(
                if (isFocused) Modifier.shadow(20.dp, shape, ambientColor = Color.White, spotColor = Color.White)
                else Modifier
            )
            .clip(shape)
            .background(bgBrush)
            .border(
                width = if (isFocused) 4.dp else 1.dp,
                color = if (isFocused) Color.White else Color.White.copy(alpha = 0.12f),
                shape = shape
            )
            .onFocusChanged { rawFocused = it.isFocused || it.hasFocus }
            .combinedClickable(
                interactionSource = interactionSource,
                indication = null,
                onClick = onClick,
                onLongClick = onToggleFavorite
            )
            .padding(12.dp),
        verticalArrangement = Arrangement.SpaceBetween
    ) {
        // Ligne supérieure : numéro de chaîne + badge DIRECT + étoile favori
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(8.dp))
                    .background(if (isFocused) Color.Black.copy(alpha = 0.12f) else Color.White.copy(alpha = 0.12f))
                    .padding(horizontal = 9.dp, vertical = 3.dp)
            ) {
                Text(
                    "$displayNumber",
                    color = primaryText,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Black
                )
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .background(Color(0xFFE50914))
                        .padding(horizontal = 7.dp, vertical = 2.dp)
                ) {
                    Text("DIRECT", color = Color.White, fontSize = 10.sp, fontWeight = FontWeight.Black)
                }
                Icon(
                    imageVector = if (isFavorite) Icons.Default.Star else Icons.Default.StarOutline,
                    contentDescription = if (isFavorite) "Chaîne favorite" else "Ajouter aux favoris",
                    tint = if (isFavorite) Color(0xFFFACC15) else secondaryText,
                    modifier = Modifier.size(18.dp)
                )
            }
        }

        // Logo centré de la chaîne (fond neutre pour garder les logos nets et lisibles)
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(if (isTV) 74.dp else 64.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(if (isFocused) Color(0xFF14151F) else Color.Black.copy(alpha = 0.36f))
                .padding(horizontal = 12.dp, vertical = 8.dp),
            contentAlignment = Alignment.Center
        ) {
            if (!channel.logo.isNullOrBlank()) {
                AsyncImage(
                    model = channel.logo,
                    contentDescription = channel.name,
                    contentScale = ContentScale.Fit,
                    modifier = Modifier.fillMaxSize()
                )
            } else {
                val mono = channel.name
                    .replace(Regex("[^A-Za-z0-9+]"), " ")
                    .trim()
                    .split(Regex("\\s+"))
                    .take(2)
                    .joinToString(" ") { it.take(3) }
                    .uppercase()
                    .ifBlank { "TV" }
                Text(mono, color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Black)
            }
        }

        // Nom de la chaîne + catégorie
        Column {
            Text(
                channel.name,
                color = primaryText,
                fontSize = if (isTV) 14.sp else 13.sp,
                fontWeight = FontWeight.ExtraBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                channel.category.ifBlank { "Chaîne en direct" },
                color = secondaryText,
                fontSize = 11.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
fun TvFreeboxHomeScreen(appState: AppState) {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val clock = rememberLiveClockText()
    val hPad = if (appState.isTV) 42.dp else 16.dp
    val selCat = appState.tvSelectedCategory
    val visibleChannels = remember(appState.tvChannels, appState.tvFavorites, selCat) {
        when (selCat) {
            "__favs__" -> appState.tvFavorites
            "__all__" -> appState.tvChannels
            else -> appState.tvChannels.filter { it.category == selCat || it.genres.contains(selCat) }
        }
    }

    LaunchedEffect(appState.activeProfileId, appState.activeProfileIsTvMode) {
        if (appState.tvChannels.isEmpty() && !appState.isLoadingTvHome) {
            appState.refreshHome()
        }
    }

    if (appState.isLoadingTvHome && appState.tvChannels.isEmpty()) {
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                CircularProgressIndicator(color = Color(0xFFE50914))
                Text("Chargement des chaînes TV en direct...", color = Color.White.copy(alpha = 0.82f))
            }
        }
        return
    }

    LazyVerticalGrid(
        columns = GridCells.Adaptive(if (appState.isTV) 225.dp else 165.dp),
        contentPadding = PaddingValues(horizontal = hPad, vertical = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(14.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
        modifier = Modifier.fillMaxSize()
    ) {
        // Bannière directe de mise à jour disponible sur l'accueil
        val updateVer = appState.availableUpdateVersion
        if (updateVer != null && !appState.updateDismissedForSession) {
            item(span = { GridItemSpan(maxLineSpan) }, key = "tv_update_banner") {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .background(Color(0xFF281014))
                        .border(1.5.dp, Color(0xFFE50914).copy(alpha = 0.8f), RoundedCornerShape(16.dp))
                        .padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text("Mise à jour Pinceflix v$updateVer disponible", color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Black)
                    if (appState.isDownloadingUpdate) {
                        LinearProgressIndicator(
                            progress = { (appState.updateDownloadProgress / 100f).coerceIn(0f, 1f) },
                            modifier = Modifier.fillMaxWidth().height(6.dp).clip(RoundedCornerShape(999.dp)),
                            color = Color(0xFFE50914),
                            trackColor = Color.White.copy(alpha = 0.16f)
                        )
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        PinceflixFocusButton(
                            text = if (appState.isDownloadingUpdate) "Téléchargement (${appState.updateDownloadProgress} %)…" else "Mettre à jour maintenant",
                            icon = Icons.Default.SystemUpdate,
                            primary = true,
                            enabled = !appState.isDownloadingUpdate,
                            onClick = { appState.downloadAndInstallUpdate(context) }
                        )
                        PinceflixFocusButton(text = "Plus tard", onClick = { appState.updateDismissedForSession = true })
                    }
                }
            }
        }

        // En-tête TV type Freebox (EN DIRECT + Horloge + Reprendre dernière chaîne)
        item(span = { GridItemSpan(maxLineSpan) }, key = "tv_freebox_header") {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(18.dp))
                    .background(
                        Brush.horizontalGradient(
                            listOf(Color(0xFF171822), Color(0xFF12131B), Color(0xFF3B1016))
                        )
                    )
                    .border(1.dp, Color.White.copy(alpha = 0.12f), RoundedCornerShape(18.dp))
                    .padding(if (appState.isTV) 22.dp else 16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(Color(0xFFE50914).copy(alpha = 0.25f))
                            .border(1.dp, Color(0xFFE50914), RoundedCornerShape(999.dp))
                            .padding(horizontal = 10.dp, vertical = 4.dp)
                    ) {
                        Box(Modifier.size(8.dp).clip(CircleShape).background(Color(0xFFFF2B37)))
                        Text("EN DIRECT", color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Black)
                    }
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .background(Color.White.copy(alpha = 0.10f))
                            .padding(horizontal = 10.dp, vertical = 4.dp)
                    ) {
                        Text(clock, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                    }
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .background(Color.White.copy(alpha = 0.10f))
                            .padding(horizontal = 10.dp, vertical = 4.dp)
                    ) {
                        Text("${appState.tvChannels.size} chaînes", color = Color.White.copy(alpha = 0.86f), fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    }
                }

                Text(
                    "Pinceflix TV — ${appState.activeProfile?.name ?: "Chaînes TV"}",
                    color = Color.White,
                    fontSize = if (appState.isTV) 26.sp else 20.sp,
                    fontWeight = FontWeight.Black
                )
                Text(
                    if (appState.isTV) "Zapping en direct (sans films ni séries) • OK = regarder • Maintenir OK = épingler en Favori TV"
                    else "Zapping en direct (sans films ni séries) • Touchez une chaîne pour la lancer • Appui long = Favori TV",
                    color = Color.White.copy(alpha = 0.72f),
                    fontSize = 12.sp
                )

                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    val last = appState.lastTvChannel
                    if (last != null) {
                        PinceflixFocusButton(
                            text = "Reprendre : ${last.name}",
                            icon = Icons.Default.PlayArrow,
                            primary = true,
                            onClick = { appState.openTvChannel(last) }
                        )
                    }
                    PinceflixFocusButton(
                        text = "Actualiser",
                        icon = Icons.Default.Refresh,
                        onClick = { scope.launch { appState.refreshHome() } }
                    )
                }

                if (appState.tvStatusMessage.isNotBlank()) {
                    Text(appState.tvStatusMessage, color = Color(0xFFFBBF24), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }

        // Barre de catégories TV (Toutes, Favoris, + catégories dynamiques)
        item(span = { GridItemSpan(maxLineSpan) }, key = "tv_cat_bar") {
            LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                item(key = "__all__") {
                    PinceflixFocusPill(
                        text = "Toutes (${appState.tvChannels.size})",
                        icon = Icons.Default.LiveTv,
                        selected = selCat == "__all__",
                        onClick = { appState.tvSelectedCategory = "__all__" },
                        fontSize = 13.sp
                    )
                }
                if (appState.tvFavorites.isNotEmpty()) {
                    item(key = "__favs__") {
                        PinceflixFocusPill(
                            text = "Favoris (${appState.tvFavorites.size})",
                            icon = Icons.Default.Star,
                            selected = selCat == "__favs__",
                            onClick = { appState.tvSelectedCategory = "__favs__" },
                            fontSize = 13.sp
                        )
                    }
                }
                items(appState.tvCategories, key = { it }) { cat ->
                    PinceflixFocusPill(
                        text = cat,
                        selected = selCat == cat,
                        onClick = { appState.tvSelectedCategory = cat },
                        fontSize = 13.sp
                    )
                }
            }
        }

        if (visibleChannels.isEmpty()) {
            item(span = { GridItemSpan(maxLineSpan) }, key = "tv_empty") {
                Text(
                    if (selCat == "__favs__") "Aucune chaîne favorite. Maintenez OK sur une chaîne pour l'ajouter ici."
                    else "Aucune chaîne TV trouvée sur les addons de ce profil.",
                    color = Color.White.copy(alpha = 0.65f),
                    modifier = Modifier.padding(vertical = 24.dp)
                )
            }
        } else {
            itemsIndexed(visibleChannels, key = { _, ch -> ch.uniqueKey }) { idx, ch ->
                TvFreeboxChannelCard(
                    channel = ch,
                    displayNumber = ch.channelNumber.takeIf { it > 0 } ?: (idx + 1),
                    isFavorite = appState.isTvFavorite(ch),
                    isTV = appState.isTV,
                    onClick = { appState.openTvChannel(ch) },
                    onToggleFavorite = { appState.toggleTvFavorite(ch) }
                )
            }
        }
    }
}

@Composable
fun TvFavoritesScreen(appState: AppState) {
    val hPad = if (appState.isTV) 42.dp else 16.dp
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = hPad, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Text(
            "Favoris TV (${appState.tvFavorites.size})",
            color = Color.White,
            fontSize = if (appState.isTV) 26.sp else 20.sp,
            fontWeight = FontWeight.Black
        )
        if (appState.tvFavorites.isEmpty()) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Text(
                    "Aucune chaîne favorite. Maintenez OK sur une chaîne dans « TV en direct » pour l'épingler ici.",
                    color = Color.White.copy(alpha = 0.65f)
                )
            }
        } else {
            LazyVerticalGrid(
                columns = GridCells.Adaptive(if (appState.isTV) 225.dp else 165.dp),
                horizontalArrangement = Arrangement.spacedBy(14.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp),
                modifier = Modifier.fillMaxSize()
            ) {
                itemsIndexed(appState.tvFavorites, key = { _, ch -> ch.uniqueKey }) { idx, ch ->
                    TvFreeboxChannelCard(
                        channel = ch,
                        displayNumber = ch.channelNumber.takeIf { it > 0 } ?: (idx + 1),
                        isFavorite = true,
                        isTV = appState.isTV,
                        onClick = { appState.openTvChannel(ch) },
                        onToggleFavorite = { appState.toggleTvFavorite(ch) }
                    )
                }
            }
        }
    }
}

@Composable
fun TvSearchScreen(appState: AppState) {
    val scope = rememberCoroutineScope()
    var query by remember { mutableStateOf("") }
    var remoteResults by remember { mutableStateOf<List<TvChannelItem>>(emptyList()) }
    var searching by remember { mutableStateOf(false) }
    val hPad = if (appState.isTV) 42.dp else 16.dp

    // Filtre instantané 100 % chaînes TV uniquement (aucun film ni série !)
    val localMatches = remember(query, appState.tvChannels) {
        val q = query.trim().lowercase()
        if (q.isEmpty()) appState.tvChannels.take(40)
        else appState.tvChannels.filter { ch ->
            "${ch.channelNumber} ${ch.name} ${ch.category} ${ch.genres.joinToString(" ")}".lowercase().contains(q)
        }
    }
    val combined = remember(localMatches, remoteResults) {
        val seen = HashSet<String>()
        val out = mutableListOf<TvChannelItem>()
        (localMatches + remoteResults).forEach { ch ->
            if (seen.add(ch.uniqueKey)) out.add(ch)
        }
        out
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = hPad, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        Text("Rechercher une chaîne TV", color = Color.White, fontSize = if (appState.isTV) 24.sp else 19.sp, fontWeight = FontWeight.Black)
        Row(
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            OutlinedTextField(
                value = query,
                onValueChange = { query = it },
                placeholder = { Text("Ex. TF1, Canal+, beIN, M6, Sport...") },
                singleLine = true,
                modifier = Modifier.weight(1f)
            )
            PinceflixFocusButton(
                text = "Chercher",
                icon = Icons.Default.Search,
                primary = true,
                onClick = {
                    if (query.isBlank()) return@PinceflixFocusButton
                    scope.launch {
                        searching = true
                        remoteResults = appState.searchTvChannels(query)
                        searching = false
                    }
                }
            )
        }

        if (searching) {
            LinearProgressIndicator(modifier = Modifier.fillMaxWidth(), color = Color(0xFFE50914))
        }

        Text(
            if (query.isBlank()) "${combined.size} chaîne(s) disponibles" else "${combined.size} chaîne(s) trouvée(s)",
            color = Color.White.copy(alpha = 0.68f),
            fontSize = 13.sp
        )

        LazyVerticalGrid(
            columns = GridCells.Adaptive(if (appState.isTV) 225.dp else 165.dp),
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            modifier = Modifier.fillMaxSize()
        ) {
            itemsIndexed(combined, key = { _, ch -> ch.uniqueKey }) { idx, ch ->
                TvFreeboxChannelCard(
                    channel = ch,
                    displayNumber = ch.channelNumber.takeIf { it > 0 } ?: (idx + 1),
                    isFavorite = appState.isTvFavorite(ch),
                    isTV = appState.isTV,
                    onClick = { appState.openTvChannel(ch) },
                    onToggleFavorite = { appState.toggleTvFavorite(ch) }
                )
            }
        }
    }
}
