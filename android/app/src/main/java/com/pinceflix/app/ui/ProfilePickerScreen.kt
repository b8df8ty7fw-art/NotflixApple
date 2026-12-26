package com.pinceflix.app.ui

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.Base64
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Email
import androidx.compose.material.icons.filled.Language
import androidx.compose.material.icons.filled.PhotoLibrary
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
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import coil.compose.AsyncImage
import com.pinceflix.app.data.AddonProfile
import com.pinceflix.app.data.QRCodeHelper
import com.pinceflix.app.store.AppState
import kotlinx.coroutines.launch
import java.io.ByteArrayOutputStream

fun parseHexColor(hex: String): Color = try {
    Color(android.graphics.Color.parseColor(hex))
} catch (_: Exception) {
    Color(0xFFB91C1C)
}

object ProfilePhotoUtils {
    fun encodeUriToSquareBase64(context: Context, uri: Uri, maxDim: Int = 256): String? {
        return try {
            val rawBytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: return null
            val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(rawBytes, 0, rawBytes.size, opts)
            var sample = 1
            while (opts.outWidth / sample > maxDim * 2 && opts.outHeight / sample > maxDim * 2) {
                sample *= 2
            }
            val decOpts = BitmapFactory.Options().apply { inSampleSize = sample }
            val bmp = BitmapFactory.decodeByteArray(rawBytes, 0, rawBytes.size, decOpts) ?: return null
            val side = minOf(bmp.width, bmp.height).coerceAtLeast(1)
            val x = (bmp.width - side) / 2
            val y = (bmp.height - side) / 2
            val cropped = Bitmap.createBitmap(bmp, x, y, side, side)
            val scaled = if (side > maxDim) Bitmap.createScaledBitmap(cropped, maxDim, maxDim, true) else cropped
            val baos = ByteArrayOutputStream()
            scaled.compress(Bitmap.CompressFormat.JPEG, 82, baos)
            Base64.encodeToString(baos.toByteArray(), Base64.NO_WRAP)
        } catch (_: Exception) {
            null
        }
    }

    fun decodeBase64Bitmap(raw: String?): Bitmap? {
        val clean = raw?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        return try {
            val pure = if (clean.startsWith("data:") && clean.contains(",")) clean.substringAfter(",") else clean
            val bytes = Base64.decode(pure, Base64.DEFAULT)
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        } catch (_: Exception) {
            null
        }
    }
}

@Composable
fun ProfileAvatarContent(
    profile: AddonProfile?,
    letterFontSize: TextUnit,
    modifier: Modifier = Modifier
) {
    val bmp = remember(profile?.avatarImageBase64) {
        ProfilePhotoUtils.decodeBase64Bitmap(profile?.avatarImageBase64)
    }
    Box(
        modifier = modifier.background(parseHexColor(profile?.colorHex ?: "#B91C1C")),
        contentAlignment = Alignment.Center
    ) {
        when {
            bmp != null -> {
                Image(
                    bitmap = bmp.asImageBitmap(),
                    contentDescription = profile?.name ?: "Profil",
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize()
                )
            }
            !profile?.avatarImageUrl.isNullOrBlank() -> {
                AsyncImage(
                    model = profile?.avatarImageUrl,
                    contentDescription = profile?.name ?: "Profil",
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxSize()
                )
            }
            else -> {
                Text(
                    text = (profile?.name ?: "P").take(1).uppercase(),
                    color = Color.White,
                    fontSize = letterFontSize,
                    fontWeight = FontWeight.Black
                )
            }
        }
    }
}

@Composable
fun ProfilePickerScreen(appState: AppState) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var showAddForm by remember { mutableStateOf(false) }
    var showNuvioEmailForm by remember { mutableStateOf(false) }
    var nuvioEmailIn by remember { mutableStateOf("") }
    var nuvioPassIn by remember { mutableStateOf("") }
    var isManaging by remember { mutableStateOf(false) }
    var editingProfileId by remember { mutableStateOf<String?>(null) }
    var avatarUrlDraft by remember { mutableStateOf("") }
    var photoStatusMsg by remember { mutableStateOf("") }
    var newName by remember { mutableStateOf("") }
    var newUrl by remember { mutableStateOf("") }
    val scroll = rememberScrollState()
    val palette = listOf("#B91C1C", "#1D4ED8", "#15803D", "#B45309", "#7E22CE", "#334155")
    val editingProfile = appState.profiles.firstOrNull { it.id == editingProfileId }

    val photoPickerLauncher = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        val target = editingProfile ?: return@rememberLauncherForActivityResult
        if (uri != null) {
            val b64 = ProfilePhotoUtils.encodeUriToSquareBase64(context, uri)
            if (b64 != null) {
                appState.updateProfileAvatar(target, base64 = b64, imageUrl = null)
                avatarUrlDraft = ""
                photoStatusMsg = "Photo enregistrée pour ${target.name} !"
            } else {
                photoStatusMsg = "Impossible de lire cette image."
            }
        }
    }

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
            if (isManaging) "Modifier l'icône d'un profil" else "Qui est-ce ?",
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
                            .clickable(interactionSource = interactionSource, indication = null) {
                                if (isManaging) {
                                    editingProfileId = profile.id
                                    avatarUrlDraft = profile.avatarImageUrl ?: ""
                                    photoStatusMsg = ""
                                } else {
                                    appState.selectProfile(profile)
                                }
                            }
                            .padding(6.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(boxSize)
                                .then(if (focused) Modifier.shadow(18.dp, RoundedCornerShape(18.dp), ambientColor = Color.White, spotColor = Color.White) else Modifier)
                                .clip(RoundedCornerShape(18.dp))
                                .border(
                                    width = if (focused) 5.dp else 2.dp,
                                    color = if (focused) Color.White else Color.White.copy(alpha = 0.22f),
                                    shape = RoundedCornerShape(18.dp)
                                ),
                            contentAlignment = Alignment.Center
                        ) {
                            ProfileAvatarContent(
                                profile = profile,
                                letterFontSize = if (appState.isTV) 62.sp else 44.sp,
                                modifier = Modifier.fillMaxSize()
                            )
                            if (isManaging) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .background(Color.Black.copy(alpha = 0.45f)),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(Icons.Default.Edit, contentDescription = "Modifier", tint = Color.White, modifier = Modifier.size(38.dp))
                                }
                            }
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
                            } else if (appState.isProfileKidsMode(profile)) {
                                Box(
                                    modifier = Modifier
                                        .align(Alignment.TopEnd)
                                        .padding(8.dp)
                                        .clip(RoundedCornerShape(6.dp))
                                        .background(Color(0xFF16A34A))
                                        .padding(horizontal = 7.dp, vertical = 2.dp)
                                ) {
                                    Text("ENFANT", color = Color.White, fontSize = 10.sp, fontWeight = FontWeight.Black)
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
                if (appState.isTV)
                    "Connectez votre compte Nuvio par QR Code (recommandé sur TV) ou par e-mail pour retrouver automatiquement tous vos profils, réglages et votre historique."
                else
                    "Connectez votre compte Nuvio par QR Code (recommandé) ou par e-mail et mot de passe pour retrouver automatiquement tous vos profils, réglages et votre historique.",
                color = Color.White.copy(alpha = 0.72f),
                textAlign = TextAlign.Center,
                modifier = Modifier.widthIn(max = 560.dp)
            )
            Spacer(Modifier.height(20.dp))
        }

        // QR Code Nuvio en priorité dès l'écran « Qui est-ce ? » (avec lien direct sur mobile/tablette + bascule e-mail)
        val qr = appState.nuvioQR
        if (qr != null) {
            val bmp = remember(qr.qrURL) { QRCodeHelper.generate(qr.qrURL, 380) }
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier
                    .widthIn(max = 520.dp)
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(18.dp))
                    .background(Color(0xFF14141C))
                    .border(1.dp, Color.White.copy(alpha = 0.14f), RoundedCornerShape(18.dp))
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
                    if (appState.isTV)
                        "Scannez avec votre téléphone ou ouvrez ${qr.verificationURI}"
                    else
                        "Scannez ce QR code ou ouvrez le lien directement sur cet appareil :",
                    color = Color.White.copy(alpha = 0.75f),
                    fontSize = 13.sp,
                    textAlign = TextAlign.Center
                )
                if (!appState.isTV) {
                    Spacer(Modifier.height(10.dp))
                    PinceflixFocusButton(
                        text = "Ouvrir nuvio.tv/link sur cet appareil",
                        icon = Icons.Default.Language,
                        primary = true,
                        onClick = {
                            runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(qr.qrURL))) }
                        }
                    )
                }
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    PinceflixFocusButton(text = "Nouveau QR", onClick = { appState.startNuvioQRLogin() })
                    PinceflixFocusButton(
                        text = "Par e-mail",
                        icon = Icons.Default.Email,
                        onClick = {
                            appState.cancelNuvioQR()
                            showNuvioEmailForm = true
                        }
                    )
                    PinceflixFocusButton(text = "Annuler", onClick = { appState.cancelNuvioQR() })
                }
            }
            Spacer(Modifier.height(16.dp))
        }

        // Option directe par e-mail & mot de passe (idéal sur smartphone & tablette Android)
        if (showNuvioEmailForm && appState.nuvioEmail == null) {
            Column(
                modifier = Modifier
                    .widthIn(max = 520.dp)
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(18.dp))
                    .background(Color(0xFF14141C))
                    .border(1.dp, Color.White.copy(alpha = 0.14f), RoundedCornerShape(18.dp))
                    .padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Text("Connexion Nuvio par e-mail et mot de passe", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 15.sp)
                PinceflixTvTextField(
                    value = nuvioEmailIn,
                    onValueChange = { nuvioEmailIn = it },
                    label = "Adresse e-mail Nuvio",
                    isTV = appState.isTV,
                    modifier = Modifier.fillMaxWidth()
                )
                PinceflixTvTextField(
                    value = nuvioPassIn,
                    onValueChange = { nuvioPassIn = it },
                    label = "Mot de passe Nuvio",
                    isTV = appState.isTV,
                    isPassword = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    PinceflixFocusButton(
                        text = if (appState.isSyncingNuvio) "Connexion..." else "Se connecter",
                        icon = Icons.Default.Email,
                        primary = true,
                        onClick = {
                            if (nuvioEmailIn.isNotBlank() && nuvioPassIn.isNotBlank()) {
                                val e = nuvioEmailIn
                                val p = nuvioPassIn
                                nuvioPassIn = ""
                                appState.signInNuvio(e, p)
                            }
                        }
                    )
                    PinceflixFocusButton(
                        text = "QR Code",
                        icon = Icons.Default.QrCode2,
                        onClick = {
                            showNuvioEmailForm = false
                            appState.startNuvioQRLogin()
                        }
                    )
                    PinceflixFocusButton(text = "Fermer", onClick = { showNuvioEmailForm = false })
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

        // Éditeur de photo / icône du profil sélectionné en mode « Modifier »
        if (isManaging && editingProfile != null) {
            Column(
                modifier = Modifier
                    .widthIn(max = 560.dp)
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(18.dp))
                    .background(Color(0xFF15151E))
                    .border(1.dp, Color.White.copy(alpha = 0.14f), RoundedCornerShape(18.dp))
                    .padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    ProfileAvatarContent(
                        profile = editingProfile,
                        letterFontSize = 34.sp,
                        modifier = Modifier
                            .size(76.dp)
                            .clip(RoundedCornerShape(14.dp))
                    )
                    Column(Modifier.weight(1f)) {
                        Text("Personnaliser « ${editingProfile.name} »", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                        Text("Choisissez une photo de votre médiathèque ou un lien image.", color = Color.White.copy(alpha = 0.7f), fontSize = 12.sp)
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                    PinceflixFocusButton(
                        text = "Photo médiathèque",
                        icon = Icons.Default.PhotoLibrary,
                        primary = true,
                        onClick = {
                            runCatching { photoPickerLauncher.launch("image/*") }
                                .onFailure { photoStatusMsg = "Aucune galerie photo détectée sur cet appareil TV — utilisez un lien URL ci-dessous." }
                        }
                    )
                    if (!editingProfile.avatarImageBase64.isNullOrBlank() || !editingProfile.avatarImageUrl.isNullOrBlank()) {
                        PinceflixFocusButton(
                            text = "Supprimer photo",
                            icon = Icons.Default.Delete,
                            onClick = {
                                appState.updateProfileAvatar(editingProfile, base64 = null, imageUrl = null)
                                avatarUrlDraft = ""
                                photoStatusMsg = "Photo supprimée."
                            }
                        )
                    }
                }
                PinceflixTvTextField(
                    value = avatarUrlDraft,
                    onValueChange = { avatarUrlDraft = it },
                    label = "Ou coller l'URL d'une photo (optionnel)",
                    isTV = appState.isTV,
                    modifier = Modifier.fillMaxWidth()
                )
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (avatarUrlDraft.trim().isNotEmpty()) {
                        PinceflixFocusButton(
                            text = "Appliquer URL",
                            primary = true,
                            onClick = {
                                appState.updateProfileAvatar(editingProfile, base64 = null, imageUrl = avatarUrlDraft.trim())
                                photoStatusMsg = "Photo URL appliquée !"
                            }
                        )
                    }
                    palette.forEach { hex ->
                        Box(
                            modifier = Modifier
                                .size(30.dp)
                                .clip(CircleShape)
                                .background(parseHexColor(hex))
                                .border(
                                    width = if (editingProfile.colorHex.equals(hex, true)) 3.dp else 1.dp,
                                    color = if (editingProfile.colorHex.equals(hex, true)) Color.White else Color.White.copy(alpha = 0.3f),
                                    shape = CircleShape
                                )
                                .clickable {
                                    appState.updateProfileAvatar(
                                        editingProfile,
                                        base64 = editingProfile.avatarImageBase64,
                                        imageUrl = editingProfile.avatarImageUrl,
                                        colorHex = hex
                                    )
                                }
                        )
                    }
                }
                if (photoStatusMsg.isNotBlank()) {
                    Text(photoStatusMsg, color = Color(0xFF4ADE80), fontSize = 12.sp)
                }
            }
            Spacer(Modifier.height(18.dp))
        }

        Row(
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            if (appState.profiles.isNotEmpty()) {
                PinceflixFocusButton(
                    text = if (isManaging) "Terminer" else "Modifier les icônes",
                    icon = Icons.Default.Edit,
                    primary = isManaging,
                    onClick = {
                        isManaging = !isManaging
                        if (!isManaging) editingProfileId = null
                    }
                )
            }
            PinceflixFocusButton(
                text = if (appState.nuvioEmail != null) "Synchroniser Nuvio" else "Connexion Nuvio (QR Code)",
                icon = Icons.Default.QrCode2,
                primary = !isManaging && !showNuvioEmailForm,
                onClick = {
                    if (appState.nuvioEmail != null) {
                        scope.launch { appState.syncWithNuvio(true) }
                    } else {
                        showNuvioEmailForm = false
                        appState.startNuvioQRLogin()
                    }
                }
            )
            if (appState.nuvioEmail == null) {
                PinceflixFocusButton(
                    text = "E-mail & mot de passe",
                    icon = Icons.Default.Email,
                    primary = showNuvioEmailForm,
                    onClick = {
                        appState.cancelNuvioQR()
                        showNuvioEmailForm = !showNuvioEmailForm
                    }
                )
            }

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
                PinceflixTvTextField(
                    value = newName,
                    onValueChange = { newName = it },
                    label = "Nom du profil (ex. Salon, Famille...)",
                    isTV = appState.isTV,
                    modifier = Modifier.fillMaxWidth()
                )
                PinceflixTvTextField(
                    value = newUrl,
                    onValueChange = { newUrl = it },
                    label = "URL manifest.json AIOStreams",
                    isTV = appState.isTV,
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
