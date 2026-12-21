package com.pinceflix.app.ui

import android.media.MediaPlayer
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import com.pinceflix.app.R
import com.pinceflix.app.data.IntroSoundMode
import com.pinceflix.app.store.AppState
import kotlinx.coroutines.delay

@Composable
fun IntroScreen(appState: AppState, onFinish: () -> Unit) {
    val context = LocalContext.current
    var phase by remember { mutableIntStateOf(0) }
    var finished by remember { mutableStateOf(false) }

    val finishNow = {
        if (!finished) {
            finished = true
            onFinish()
        }
    }

    DisposableEffect(Unit) {
        var mp: MediaPlayer? = null
        if (appState.introSoundMode == IntroSoundMode.CUSTOM) {
            try {
                mp = MediaPlayer.create(context, R.raw.intro_audio)
                mp?.start()
            } catch (_: Exception) {}
        }
        onDispose {
            try {
                mp?.stop()
                mp?.release()
            } catch (_: Exception) {}
        }
    }

    LaunchedEffect(Unit) {
        delay(60)
        phase = 1
        delay(1250)
        phase = 2
        delay(650)
        phase = 3
        delay(650)
        finishNow()
    }

    val bannerAlpha by animateFloatAsState(
        targetValue = when (phase) { 1 -> 1f; else -> 0f },
        animationSpec = tween(420), label = "bannerAlpha"
    )
    val bannerScale by animateFloatAsState(
        targetValue = when (phase) { 0 -> 0.85f; 1 -> 1f; else -> 0.45f },
        animationSpec = tween(480), label = "bannerScale"
    )
    val clawAlpha by animateFloatAsState(
        targetValue = when (phase) { 2 -> 1f; 3 -> 0f; else -> 0f },
        animationSpec = tween(360), label = "clawAlpha"
    )
    val clawScale by animateFloatAsState(
        targetValue = when (phase) { 2 -> 1.15f; 3 -> 4.2f; else -> 0.7f },
        animationSpec = tween(550), label = "clawScale"
    )

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xFF0A0A0F)),
        contentAlignment = Alignment.Center
    ) {
        Image(
            painter = painterResource(id = R.drawable.pinceflix_banner),
            contentDescription = "Pinceflix",
            contentScale = ContentScale.Fit,
            modifier = Modifier
                .fillMaxWidth(if (appState.isTV) 0.56f else 0.84f)
                .scale(bannerScale)
                .alpha(bannerAlpha)
        )

        Image(
            painter = painterResource(id = R.drawable.pince_claw),
            contentDescription = null,
            contentScale = ContentScale.Fit,
            modifier = Modifier
                .height(if (appState.isTV) 180.dp else 120.dp)
                .scale(clawScale)
                .alpha(clawAlpha)
        )

        TextButton(
            onClick = finishNow,
            modifier = Modifier
                .align(Alignment.BottomEnd)
                .padding(24.dp)
        ) {
            Text("Passer", color = Color.White.copy(alpha = 0.7f))
        }
    }
}
