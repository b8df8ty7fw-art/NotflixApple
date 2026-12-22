package com.pinceflix.app.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex

val PinceflixRed = Color(0xFFE50914)

/**
 * Bulle de focus BLANCHE MOBILE haute-visibilité (accessibilité déficience visuelle & télécommande TV) :
 * - Quand l'élément a le curseur (FOCUS) : fond BLANC PUR (#FFFFFF) + texte/icône NOIR PUR (#000000) + halo + zoom 1.07x !
 * - Quand sélectionné mais SANS le curseur : fond rouge Pinceflix (#E50914) + texte blanc (la bulle blanche suit UNIQUEMENT le curseur !).
 * - Quand normal et sans curseur : fond sombre discret + texte blanc.
 */
@Composable
fun PinceflixFocusPill(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    selected: Boolean = false,
    accentColor: Color = PinceflixRed,
    unfocusedBg: Color = Color.White.copy(alpha = 0.12f),
    unfocusedText: Color = Color.White,
    enabled: Boolean = true,
    fontSize: TextUnit = 15.sp,
    horizontalPadding: Dp = 18.dp,
    verticalPadding: Dp = 10.dp,
    shape: Shape = RoundedCornerShape(999.dp)
) {
    val interactionSource = remember { MutableInteractionSource() }
    val isFocused by interactionSource.collectIsFocusedAsState()
    val scale by animateFloatAsState(
        targetValue = if (isFocused) 1.07f else 1.0f,
        animationSpec = tween(durationMillis = 90),
        label = "pillFocusScale"
    )

    val bg = when {
        isFocused -> Color.White
        selected -> accentColor
        else -> unfocusedBg
    }
    val fg = when {
        isFocused -> Color.Black
        selected -> Color.White
        else -> unfocusedText
    }
    val borderStroke = when {
        isFocused -> BorderStroke(3.dp, Color.White)
        selected -> BorderStroke(1.5.dp, Color.White.copy(alpha = 0.45f))
        else -> BorderStroke(1.dp, Color.White.copy(alpha = 0.18f))
    }

    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        modifier = modifier
            .zIndex(if (isFocused) 10f else 0f)
            .scale(scale)
            .then(if (isFocused) Modifier.shadow(14.dp, shape, ambientColor = Color.White, spotColor = Color.White) else Modifier)
            .clip(shape)
            .background(bg)
            .border(borderStroke, shape)
            .clickable(
                enabled = enabled,
                interactionSource = interactionSource,
                indication = null,
                onClick = onClick
            )
            .focusable(enabled = enabled, interactionSource = interactionSource)
            .padding(horizontal = horizontalPadding, vertical = verticalPadding)
    ) {
        if (icon != null) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = if (enabled) fg else fg.copy(alpha = 0.45f),
                modifier = Modifier.size(18.dp)
            )
        }
        Text(
            text = text,
            color = if (enabled) fg else fg.copy(alpha = 0.45f),
            fontWeight = FontWeight.Bold,
            fontSize = fontSize,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

/**
 * Bouton d'action principal / secondaire avec bulle BLANCHE MOBILE au focus.
 * Par défaut (non focalisé), un bouton principal est rouge Pinceflix (#E50914) ou gris anthracite,
 * afin que la BULLE BLANCHE reste un repère unique et immédiat de la position du curseur.
 */
@Composable
fun PinceflixFocusButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    primary: Boolean = false,
    accentColor: Color = PinceflixRed,
    enabled: Boolean = true,
    fontSize: TextUnit = 14.sp,
    horizontalPadding: Dp = 18.dp,
    verticalPadding: Dp = 11.dp
) {
    PinceflixFocusPill(
        text = text,
        onClick = onClick,
        modifier = modifier,
        icon = icon,
        selected = primary,
        accentColor = accentColor,
        unfocusedBg = Color(0xFF1E1E2B),
        unfocusedText = Color.White,
        enabled = enabled,
        fontSize = fontSize,
        horizontalPadding = horizontalPadding,
        verticalPadding = verticalPadding
    )
}

/**
 * Bouton icône circulaire (J'aime, Je n'aime pas, Retour, Lecture/Pause, -10s, +10s)
 * avec bulle circulaire BLANCHE pure + icône NOIRE + zoom 1.12x au focus.
 */
@Composable
fun PinceflixFocusIconButton(
    icon: ImageVector,
    contentDescription: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    size: Dp = 44.dp,
    iconSize: Dp = 22.dp,
    activeColor: Color? = null,
    unfocusedBg: Color = Color.White.copy(alpha = 0.14f)
) {
    val interactionSource = remember { MutableInteractionSource() }
    val isFocused by interactionSource.collectIsFocusedAsState()
    val scale by animateFloatAsState(
        targetValue = if (isFocused) 1.12f else 1.0f,
        animationSpec = tween(durationMillis = 90),
        label = "iconFocusScale"
    )
    val bg = when {
        isFocused -> Color.White
        activeColor != null -> activeColor
        else -> unfocusedBg
    }
    val tint = if (isFocused) Color.Black else Color.White

    Box(
        contentAlignment = Alignment.Center,
        modifier = modifier
            .zIndex(if (isFocused) 10f else 0f)
            .scale(scale)
            .size(size)
            .then(if (isFocused) Modifier.shadow(14.dp, CircleShape, ambientColor = Color.White, spotColor = Color.White) else Modifier)
            .clip(CircleShape)
            .background(bg)
            .border(
                width = if (isFocused) 3.dp else 1.dp,
                color = if (isFocused) Color.White else Color.White.copy(alpha = 0.22f),
                shape = CircleShape
            )
            .clickable(
                interactionSource = interactionSource,
                indication = null,
                onClick = onClick
            )
            .focusable(interactionSource = interactionSource)
    ) {
        Icon(
            imageVector = icon,
            contentDescription = contentDescription,
            tint = tint,
            modifier = Modifier.size(iconSize)
        )
    }
}

/**
 * Ligne cliquable (catégorie Réglages, source vidéo, piste Audio/ST, option de modale)
 * qui devient une BULLE BLANCHE pure (texte noir) dès qu'elle reçoit le curseur !
 */
@Composable
fun PinceflixFocusRow(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    selected: Boolean = false,
    shape: Shape = RoundedCornerShape(14.dp),
    unfocusedBg: Color = Color(0xFF171722),
    selectedBg: Color = Color(0xFF2E1218),
    contentPadding: PaddingValues = PaddingValues(horizontal = 14.dp, vertical = 12.dp),
    content: @Composable RowScope.(isFocused: Boolean) -> Unit
) {
    val interactionSource = remember { MutableInteractionSource() }
    val isFocused by interactionSource.collectIsFocusedAsState()
    val scale by animateFloatAsState(
        targetValue = if (isFocused) 1.03f else 1.0f,
        animationSpec = tween(durationMillis = 90),
        label = "rowFocusScale"
    )
    val bg = when {
        isFocused -> Color.White
        selected -> selectedBg
        else -> unfocusedBg
    }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .zIndex(if (isFocused) 10f else 0f)
            .scale(scale)
            .then(if (isFocused) Modifier.shadow(12.dp, shape, ambientColor = Color.White, spotColor = Color.White) else Modifier)
            .clip(shape)
            .background(bg)
            .border(
                width = if (isFocused) 3.dp else if (selected) 1.5.dp else 1.dp,
                color = if (isFocused) Color.White else if (selected) PinceflixRed else Color.White.copy(alpha = 0.10f),
                shape = shape
            )
            .clickable(
                interactionSource = interactionSource,
                indication = null,
                onClick = onClick
            )
            .focusable(interactionSource = interactionSource)
            .padding(contentPadding)
    ) {
        content(isFocused)
    }
}

/**
 * Ligne de réglage avec interrupteur (Switch) entièrement navigable au curseur TV avec bulle blanche.
 */
@Composable
fun PinceflixFocusSwitchRow(
    title: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    subtitle: String? = null
) {
    PinceflixFocusRow(
        onClick = { onCheckedChange(!checked) },
        selected = false,
        unfocusedBg = Color.White.copy(alpha = 0.06f),
        modifier = modifier.fillMaxWidth()
    ) { isFocused ->
        Column(Modifier.weight(1f)) {
            Text(
                title,
                color = if (isFocused) Color.Black else Color.White,
                fontWeight = FontWeight.SemiBold,
                fontSize = 14.sp
            )
            if (!subtitle.isNullOrBlank()) {
                Text(
                    subtitle,
                    color = if (isFocused) Color.Black.copy(alpha = 0.72f) else Color.White.copy(alpha = 0.68f),
                    fontSize = 12.sp
                )
            }
        }
        Spacer(Modifier.width(12.dp))
        Switch(
            checked = checked,
            onCheckedChange = null,
            colors = SwitchDefaults.colors(
                checkedThumbColor = Color.White,
                checkedTrackColor = PinceflixRed,
                uncheckedThumbColor = if (isFocused) Color.Black else Color.White,
                uncheckedTrackColor = if (isFocused) Color.Black.copy(alpha = 0.2f) else Color.White.copy(alpha = 0.25f)
            )
        )
    }
}
