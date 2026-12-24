package com.pinceflix.app.ui

import androidx.activity.compose.BackHandler
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.Text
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
import com.pinceflix.app.data.MetaPreview
import com.pinceflix.app.data.StremioClient
import com.pinceflix.app.store.AppState
import kotlinx.coroutines.delay
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
fun FavoritesScreen(appState: AppState) {
    val hPad = if (appState.isTV) 42.dp else 16.dp
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xFF0A0A0F))
            .padding(horizontal = hPad, vertical = 18.dp)
    ) {
        Text(
            "Ma liste",
            color = Color.White,
            fontSize = if (appState.isTV) 28.sp else 22.sp,
            fontWeight = FontWeight.Black
        )
        Spacer(Modifier.height(14.dp))
        if (appState.favorites.isEmpty()) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Text(
                    "Votre liste est vide. Ajoutez des films ou séries avec « + Ma liste ».",
                    color = Color.White.copy(alpha = 0.65f),
                    fontSize = 15.sp
                )
            }
        } else {
            LazyVerticalGrid(
                columns = GridCells.Adaptive(minSize = if (appState.isTV) 170.dp else 118.dp),
                horizontalArrangement = Arrangement.spacedBy(if (appState.isTV) 22.dp else 12.dp),
                verticalArrangement = Arrangement.spacedBy(if (appState.isTV) 24.dp else 14.dp),
                contentPadding = PaddingValues(bottom = 48.dp)
            ) {
                items(appState.favorites, key = { it.uniqueKey }) { item ->
                    PosterCard(
                        item = item,
                        isTV = appState.isTV,
                        onClick = { appState.openDetail(item) }
                    )
                }
            }
        }
    }
}

private data class ScreensaverSlide(
    val item: MetaPreview,
    val badge: String,
    val logoUrl: String?
)

@Composable
fun NetflixScreensaverOverlay(
    appState: AppState,
    onDismiss: () -> Unit,
    onOpenItem: (MetaPreview) -> Unit
) {
    BackHandler { onDismiss() }

    val slides = remember(appState.recommendedForYou, appState.heroSlides, appState.homeRows) {
        val out = mutableListOf<ScreensaverSlide>()
        val seen = HashSet<String>()
        fun add(item: MetaPreview, badge: String) {
            if (!seen.add(item.uniqueKey)) return
            val img = item.background ?: item.poster ?: return
            if (!img.startsWith("http")) return
            val logo = if (item.id.startsWith("tt")) "https://images.metahub.space/logo/medium/${item.id}/img" else null
            out.add(ScreensaverSlide(item, badge, logo))
        }
        val recs = appState.recommendedForYou.shuffled()
        val latest = appState.heroSlides
        val n = maxOf(recs.size, latest.size)
        for (i in 0 until n) {
            if (i < recs.size) add(recs[i], "SÉLECTIONNÉ POUR VOUS")
            if (i < latest.size) add(latest[i].item, latest[i].badge.uppercase())
            if (out.size >= 16) break
        }
        if (out.size < 8) {
            appState.homeRows.flatMap { it.items }.shuffled().forEach {
                add(it, if (it.type == "movie") "FILM TENDANCE" else "SÉRIE TENDANCE")
                if (out.size >= 16) return@forEach
            }
        }
        out.toList()
    }

    var currentIndex by remember { mutableIntStateOf(0) }
    var clockStr by remember { mutableStateOf(SimpleDateFormat("HH:mm", Locale.FRANCE).format(Date())) }
    val openFocus = remember { FocusRequester() }

    LaunchedEffect(slides.size) {
        runCatching { openFocus.requestFocus() }
        while (true) {
            delay(10_000L)
            clockStr = SimpleDateFormat("HH:mm", Locale.FRANCE).format(Date())
            if (slides.size > 1) {
                currentIndex = (currentIndex + 1) % slides.size
            }
        }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black)
            .clickable { onDismiss() }
    ) {
        if (slides.isNotEmpty()) {
            val slide = slides[currentIndex % slides.size]
            var logoFailed by remember(slide.item.uniqueKey) { mutableStateOf(false) }

            Crossfade(targetState = slide, animationSpec = tween(900), label = "screensaver") { cur ->
                val bg = cur.item.background ?: cur.item.poster ?: ""
                Box(Modifier.fillMaxSize()) {
                    AsyncImage(
                        model = bg,
                        contentDescription = null,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize()
                    )
                    Box(
                        Modifier
                            .fillMaxSize()
                            .background(
                                Brush.verticalGradient(
                                    listOf(
                                        Color.Black.copy(alpha = 0.45f),
                                        Color.Transparent,
                                        Color.Black.copy(alpha = 0.62f),
                                        Color.Black.copy(alpha = 0.94f)
                                    )
                                )
                            )
                    )
                }
            }

            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(horizontal = if (appState.isTV) 56.dp else 22.dp, vertical = if (appState.isTV) 38.dp else 24.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        "PINCEFLIX",
                        color = Color(0xFFE50914),
                        fontSize = if (appState.isTV) 26.sp else 20.sp,
                        fontWeight = FontWeight.Black,
                        letterSpacing = 2.sp
                    )
                    Text(
                        clockStr,
                        color = Color.White.copy(alpha = 0.85f),
                        fontSize = if (appState.isTV) 22.sp else 16.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }

                Spacer(Modifier.weight(1f))

                Text(
                    slide.badge,
                    color = Color.White,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Black,
                    letterSpacing = 1.4.sp,
                    modifier = Modifier
                        .clip(RoundedCornerShape(999.dp))
                        .background(Color(0xFFE50914))
                        .padding(horizontal = 14.dp, vertical = 5.dp)
                )
                Spacer(Modifier.height(12.dp))

                if (slide.logoUrl != null && !logoFailed) {
                    AsyncImage(
                        model = slide.logoUrl,
                        contentDescription = slide.item.name,
                        contentScale = ContentScale.Fit,
                        onError = { logoFailed = true },
                        modifier = Modifier
                            .heightIn(max = if (appState.isTV) 150.dp else 86.dp)
                            .widthIn(max = if (appState.isTV) 520.dp else 280.dp)
                    )
                } else {
                    Text(
                        slide.item.name,
                        color = Color.White,
                        fontSize = if (appState.isTV) 48.sp else 28.sp,
                        fontWeight = FontWeight.Black,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis
                    )
                }

                Spacer(Modifier.height(10.dp))
                val metaParts = buildList {
                    slide.item.releaseInfo?.takeIf { it.isNotBlank() }?.let { add(it) }
                    slide.item.imdbRating?.takeIf { it.isNotBlank() }?.let { add("★ $it") }
                    val g = StremioClient.translateGenres(slide.item.genres).take(3).joinToString(" • ")
                    if (g.isNotBlank()) add(g)
                }.joinToString("  •  ")
                if (metaParts.isNotBlank()) {
                    Text(metaParts, color = Color.White.copy(alpha = 0.85f), fontSize = if (appState.isTV) 16.sp else 13.sp, fontWeight = FontWeight.SemiBold)
                }
                if (!slide.item.description.isNullOrBlank()) {
                    Spacer(Modifier.height(6.dp))
                    Text(
                        slide.item.description,
                        color = Color.White.copy(alpha = 0.8f),
                        fontSize = if (appState.isTV) 15.sp else 13.sp,
                        maxLines = 3,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.widthIn(max = 760.dp)
                    )
                }

                Spacer(Modifier.height(18.dp))
                Row(
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    PinceflixFocusPill(
                        text = "Voir la fiche",
                        icon = Icons.Default.PlayArrow,
                        selected = true,
                        onClick = { onOpenItem(slide.item) },
                        modifier = Modifier.focusRequester(openFocus),
                        fontSize = if (appState.isTV) 16.sp else 14.sp,
                        horizontalPadding = 24.dp,
                        verticalPadding = 12.dp
                    )
                    PinceflixFocusPill(
                        text = "Quitter la veille",
                        icon = Icons.Default.Close,
                        selected = false,
                        onClick = onDismiss,
                        fontSize = if (appState.isTV) 16.sp else 14.sp,
                        horizontalPadding = 20.dp,
                        verticalPadding = 12.dp
                    )
                    Spacer(Modifier.weight(1f))
                    Text("${currentIndex + 1} / ${slides.size}", color = Color.White.copy(alpha = 0.6f), fontSize = 13.sp)
                }
            }
        }
    }
}
