package com.pinceflix.app.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.QrCode2
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import com.pinceflix.app.data.QRCodeHelper
import com.pinceflix.app.store.AppState

fun parseHexColor(hex: String): Color = try {
    Color(android.graphics.Color.parseColor(hex))
} catch (_: Exception) {
    Color(0xFFB91C1C)
}

@Composable
fun ProfilePickerScreen(appState: AppState) {
    var showAddForm by remember { mutableStateOf(false) }
    var newName by remember { mutableStateOf("") }
    var newUrl by remember { mutableStateOf("") }
    val scroll = rememberScrollState()

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xFF0A0A0F))
            .verticalScroll(scroll)
            .padding(horizontal = if (appState.isTV) 56.dp else 20.dp, vertical = 32.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Text(
            "PINCEFLIX",
            color = Color(0xFFE50914),
            fontSize = if (appState.isTV) 38.sp else 28.sp,
            fontWeight = FontWeight.Black,
            letterSpacing = 3.sp
        )
        Spacer(Modifier.height(10.dp))
        Text(
            "Qui est-ce ?",
            color = Color.White,
            fontSize = if (appState.isTV) 32.sp else 24.sp,
            fontWeight = FontWeight.Bold
        )
        Spacer(Modifier.height(28.dp))

        if (appState.profiles.isNotEmpty()) {
            LazyRow(
                horizontalArrangement = Arrangement.spacedBy(if (appState.isTV) 28.dp else 16.dp),
                contentPadding = PaddingValues(horizontal = 12.dp)
            ) {
                items(appState.profiles, key = { it.id }) { profile ->
                    val interactionSource = remember { MutableInteractionSource() }
                    var focused by remember { mutableStateOf(false) }
                    val scale by animateFloatAsState(
                        targetValue = if (focused) 1.08f else 1.0f,
                        animationSpec = tween(durationMillis = 85),
                        label = "profileCardFocus"
                    )
                    val boxSize = if (appState.isTV) 168.dp else 112.dp
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .zIndex(if (focused) 10f else 0f)
                            .scale(scale)
                            .onFocusChanged { focused = it.isFocused || it.hasFocus }
                            .clickable(interactionSource = interactionSource, indication = null) { appState.selectProfile(profile) }
                            .padding(6.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(boxSize)
                                .then(if (focused) Modifier.shadow(18.dp, RoundedCornerShape(18.dp), ambientColor = Color.White, spotColor = Color.White) else Modifier)
                                .clip(RoundedCornerShape(18.dp))
                                .background(parseHexColor(profile.colorHex))
                                .border(
                                    width = if (focused) 5.dp else 2.dp,
                                    color = if (focused) Color.White else Color.White.copy(alpha = 0.22f),
                                    shape = RoundedCornerShape(18.dp)
                                ),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = profile.name.take(1).uppercase(),
                                color = Color.White,
                                fontSize = if (appState.isTV) 62.sp else 44.sp,
                                fontWeight = FontWeight.Black
                            )
                            if (appState.isProfileTvMode(profile)) {
                                Box(
                                    modifier = Modifier
                                        .align(Alignment.TopEnd)
                                        .padding(8.dp)
                                        .clip(RoundedCornerShape(6.dp))
                                        .background(Color(0xFFE50914))
                                        .padding(horizontal = 7.dp, vertical = 2.dp)
                                ) {
                                    Text("TV", color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Black)
                                }
                            }
                        }
                        Spacer(Modifier.height(10.dp))
                        Text(
                            text = profile.name,
                            color = if (focused) Color.Black else Color.White.copy(alpha = 0.88f),
                            fontSize = if (appState.isTV) 20.sp else 15.sp,
                            fontWeight = FontWeight.Bold,
                            modifier = Modifier
                                .clip(RoundedCornerShape(999.dp))
                                .background(if (focused) Color.White else Color.Transparent)
                                .padding(horizontal = 14.dp, vertical = 4.dp)
                        )
                    }
                }
            }
            Spacer(Modifier.height(28.dp))
        } else {
            Text(
                "Connectez votre compte Nuvio par QR Code pour retrouver automatiquement tous vos profils AIOStreams et votre historique.",
                color = Color.White.copy(alpha = 0.72f),
                textAlign = TextAlign.Center,
                modifier = Modifier.widthIn(max = 560.dp)
            )
            Spacer(Modifier.height(20.dp))
        }

        // QR Code Nuvio direct dès l'écran « Qui est-ce ? » (zéro saisie pénible sur Android TV !)
        val qr = appState.nuvioQR
        if (qr != null) {
            val bmp = remember(qr.qrURL) { QRCodeHelper.generate(qr.qrURL, 380) }
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier
                    .clip(RoundedCornerShape(18.dp))
                    .background(Color(0xFF14141C))
                    .padding(20.dp)
            ) {
                if (bmp != null) {
                    Image(
                        bitmap = bmp.asImageBitmap(),
                        contentDescription = "QR code Nuvio ${qr.userCode}",
                        modifier = Modifier
                            .size(190.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(Color.White)
                            .padding(8.dp)
                    )
                    Spacer(Modifier.height(10.dp))
                }
                Text(
                    qr.userCode,
                    color = Color.White,
                    fontSize = 28.sp,
                    fontWeight = FontWeight.Black,
                    fontFamily = FontFamily.Monospace,
                    letterSpacing = 4.sp
                )
                Spacer(Modifier.height(6.dp))
                Text(
                    "Scannez avec votre téléphone ou ouvrez ${qr.verificationURI}",
                    color = Color.White.copy(alpha = 0.75f),
                    fontSize = 13.sp,
                    textAlign = TextAlign.Center
                )
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    PinceflixFocusButton(text = "Nouveau QR", onClick = { appState.startNuvioQRLogin() })
                    PinceflixFocusButton(text = "Annuler", onClick = { appState.cancelNuvioQR() })
                }
            }
            Spacer(Modifier.height(16.dp))
        }

        if (appState.nuvioStatus.isNotBlank()) {
            Text(
                appState.nuvioStatus,
                color = Color(0xFFFBBF24),
                fontSize = 13.sp,
                textAlign = TextAlign.Center
            )
            Spacer(Modifier.height(12.dp))
        }

        Row(
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            PinceflixFocusButton(
                text = if (appState.nuvioEmail != null) "Synchroniser Nuvio" else "Connexion Nuvio (QR Code)",
                icon = Icons.Default.QrCode2,
                primary = true,
                onClick = { appState.startNuvioQRLogin() }
            )

            // Épuration demandée : masquer la case manuelle AIOStreams dès que les profils Nuvio sont présents
            if (appState.profiles.isEmpty()) {
                PinceflixFocusButton(
                    text = "Source manuelle",
                    icon = Icons.Default.Add,
                    onClick = { showAddForm = !showAddForm }
                )
            }
        }

        if (showAddForm) {
            Spacer(Modifier.height(20.dp))
            Column(
                modifier = Modifier
                    .widthIn(max = 480.dp)
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .background(Color(0xFF15151E))
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                OutlinedTextField(
                    value = newName,
                    onValueChange = { newName = it },
                    label = { Text("Nom du profil (ex. Salon, Famille...)") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = newUrl,
                    onValueChange = { newUrl = it },
                    label = { Text("URL manifest.json AIOStreams") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                PinceflixFocusButton(
                    text = "Ajouter et activer",
                    primary = true,
                    enabled = newUrl.trim().isNotEmpty(),
                    onClick = {
                        appState.addProfile(newName, newUrl)
                        newName = ""
                        newUrl = ""
                        showAddForm = false
                    },
                    modifier = Modifier.fillMaxWidth()
                )
            }
        }
    }
}
