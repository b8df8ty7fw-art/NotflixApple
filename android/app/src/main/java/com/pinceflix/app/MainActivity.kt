package com.pinceflix.app

import android.graphics.Bitmap
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.viewModels
import androidx.lifecycle.lifecycleScope
import coil.Coil
import kotlinx.coroutines.launch
import coil.ImageLoader
import coil.disk.DiskCache
import coil.memory.MemoryCache
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.pinceflix.app.store.AppState
import com.pinceflix.app.ui.*

private val PinceflixDarkScheme = darkColorScheme(
    primary = Color(0xFFE50914),
    onPrimary = Color.White,
    background = Color(0xFF0A0A0F),
    surface = Color(0xFF12121A),
    onBackground = Color.White,
    onSurface = Color.White
)

class MainActivity : ComponentActivity() {
    private val appState: AppState by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Optimisation RAM Chromecast 4K / Android TV (2 Go RAM) :
        // Bitmaps RGB_565 (-50 % RAM), cache mémoire plafonné à 14 % (TV) / 22 % (mobile), zéro crossfade lourd sur TV !
        val tvMode = appState.isTV
        Coil.setImageLoader(
            ImageLoader.Builder(applicationContext)
                .bitmapConfig(Bitmap.Config.RGB_565)
                .allowHardware(true)
                .crossfade(!tvMode)
                .memoryCache {
                    MemoryCache.Builder(applicationContext)
                        .maxSizePercent(if (tvMode) 0.14 else 0.22)
                        .build()
                }
                .diskCache {
                    DiskCache.Builder()
                        .directory(cacheDir.resolve("coil_posters"))
                        .maxSizeBytes(80L * 1024L * 1024L)
                        .build()
                }
                .build()
        )
        setContent {
            MaterialTheme(colorScheme = PinceflixDarkScheme) {
                PinceflixRoot(appState)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        lifecycleScope.launch { appState.refreshWatchProgressQuick() }
    }
}

@Composable
private fun PinceflixRoot(appState: AppState) {
    BackHandler(enabled = appState.activePlayback != null || appState.activeDetailPreview != null) {
        when {
            appState.activePlayback != null -> appState.activePlayback = null
            appState.activeDetailPreview != null -> appState.closeDetail()
        }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xFF0A0A0F))
    ) {
        when {
            appState.showIntroNow -> {
                IntroScreen(appState = appState) {
                    appState.showIntroNow = false
                }
            }
            appState.showProfilePicker || appState.activeProfile == null -> {
                ProfilePickerScreen(appState = appState)
            }
            appState.activePlayback != null -> {
                PlayerScreen(
                    appState = appState,
                    request = appState.activePlayback!!,
                    onExit = { appState.activePlayback = null }
                )
            }
            appState.activeDetailPreview != null -> {
                DetailScreen(
                    appState = appState,
                    preview = appState.activeDetailPreview!!,
                    autoResumeEpId = appState.activeDetailResumeEpId
                )
            }
            else -> {
                MainShell(appState = appState)
            }
        }
    }
}

@Composable
private fun MainShell(appState: AppState) {
    val tabs = listOf(
        Triple(0, "Accueil", Icons.Default.Home),
        Triple(1, "Recherche", Icons.Default.Search),
        Triple(2, "Au hasard", Icons.Default.Shuffle),
        Triple(3, "Mon Pinceflix", Icons.Default.Person)
    )

    if (appState.isTV) {
        // Barre unique tout en haut sur Android TV / Google TV :
        // [PINCEFLIX à gauche] — [4 onglets au centre] — [Avatar profil tout en haut à droite]
        Column(Modifier.fillMaxSize()) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .fillMaxWidth()
                    .background(Color(0xFF08080D))
                    .padding(horizontal = 42.dp, vertical = 16.dp)
            ) {
                Text("PINCEFLIX", color = Color(0xFFE50914), fontSize = 24.sp, fontWeight = FontWeight.Black, letterSpacing = 2.sp)
                Spacer(Modifier.weight(1f))
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    tabs.forEach { (idx, title, icon) ->
                        val sel = appState.selectedTab == idx
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(if (sel) Color.White else Color.White.copy(alpha = 0.10f))
                                .clickable { appState.selectedTab = idx }
                                .focusable()
                                .padding(horizontal = 18.dp, vertical = 10.dp)
                        ) {
                            Icon(icon, contentDescription = null, tint = if (sel) Color.Black else Color.White, modifier = Modifier.size(18.dp))
                            Text(title, color = if (sel) Color.Black else Color.White, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                        }
                    }
                }
                Spacer(Modifier.weight(1f))
                ProfileTopRightAvatar(appState)
            }
            Box(Modifier.weight(1f)) {
                when (appState.selectedTab) {
                    0 -> HomeScreen(appState)
                    1 -> SearchScreen(appState)
                    2 -> RandomPickerScreen(appState)
                    else -> SettingsScreen(appState)
                }
            }
        }
    } else {
        // Téléphone / Tablette Android : barre haute + barre basse 4 onglets Netflix
        Scaffold(
            containerColor = Color(0xFF0A0A0F),
            topBar = {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier
                        .fillMaxWidth()
                        .statusBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 10.dp)
                ) {
                    Text("PINCEFLIX", color = Color(0xFFE50914), fontSize = 22.sp, fontWeight = FontWeight.Black, letterSpacing = 1.5.sp)
                    Spacer(Modifier.weight(1f))
                    ProfileTopRightAvatar(appState)
                }
            },
            bottomBar = {
                NavigationBar(containerColor = Color(0xFF0E0E15)) {
                    tabs.forEach { (idx, title, icon) ->
                        NavigationBarItem(
                            selected = appState.selectedTab == idx,
                            onClick = { appState.selectedTab = idx },
                            icon = { Icon(icon, contentDescription = title) },
                            label = { Text(title, fontSize = 11.sp) }
                        )
                    }
                }
            }
        ) { inner ->
            Box(Modifier.fillMaxSize().padding(inner)) {
                when (appState.selectedTab) {
                    0 -> HomeScreen(appState)
                    1 -> SearchScreen(appState)
                    2 -> RandomPickerScreen(appState)
                    else -> SettingsScreen(appState)
                }
            }
        }
    }
}

@Composable
private fun ProfileTopRightAvatar(appState: AppState) {
    val prof = appState.activeProfile
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier
            .clip(RoundedCornerShape(999.dp))
            .background(Color.White.copy(alpha = 0.12f))
            .clickable { appState.showProfilePicker = true }
            .focusable()
            .padding(start = 6.dp, end = 12.dp, top = 5.dp, bottom = 5.dp)
    ) {
        Box(
            modifier = Modifier
                .size(28.dp)
                .clip(CircleShape)
                .background(parseHexColor(prof?.colorHex ?: "#B91C1C")),
            contentAlignment = Alignment.Center
        ) {
            Text((prof?.name ?: "P").take(1).uppercase(), color = Color.White, fontWeight = FontWeight.Black, fontSize = 13.sp)
        }
        Text(prof?.name ?: "Profil", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
    }
}
