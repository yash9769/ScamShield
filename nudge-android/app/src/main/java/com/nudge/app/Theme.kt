package com.nudge.app

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

object Palette {
    val bg = Color(0xFF0D0E12)
    val bgTop = Color(0xFF1A1536)
    val accent2 = Color(0xFFB36CFF)
    val card = Color(0xFF181A21)
    val cardHi = Color(0xFF242733)
    val accent = Color(0xFF8B7BFF)
    val mint = Color(0xFF4FE3B0)
    val warn = Color(0xFFFF6B7A)
    val text = Color(0xFFF2F3F7)
    val sub = Color(0xFF8D93A5)
}

@Composable
fun NudgeTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = Palette.accent,
            background = Palette.bg,
            surface = Palette.card,
            onSurface = Palette.text,
            onBackground = Palette.text,
        ),
        content = content,
    )
}
