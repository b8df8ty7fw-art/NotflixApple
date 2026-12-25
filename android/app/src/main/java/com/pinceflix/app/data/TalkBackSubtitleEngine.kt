package com.pinceflix.app.data

import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaDataSource
import android.media.MediaPlayer
import android.media.audiofx.LoudnessEnhancer
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.text.SpannableString
import android.text.Spanned
import android.text.style.LocaleSpan
import android.view.View
import android.view.accessibility.AccessibilityManager
import android.widget.TextView
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.util.Collections
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

data class SubtitleCue(
    val id: Int,
    val startMs: Long,
    val endMs: Long,
    val text: String
)

object AudioOutputHelper {
    fun isHeadphoneConnected(context: Context): Boolean {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return false
        val outputs = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        return outputs.any { dev ->
            when (dev.type) {
                AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                AudioDeviceInfo.TYPE_WIRED_HEADSET,
                AudioDeviceInfo.TYPE_BLUETOOTH_A2DP,
                AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
                AudioDeviceInfo.TYPE_USB_HEADSET -> true
                else -> Build.VERSION.SDK_INT >= 31 && (
                    dev.type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
                    dev.type == AudioDeviceInfo.TYPE_BLE_SPEAKER
                )
            }
        }
    }

    fun activeOutputSummary(context: Context): String {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return "Sortie système"
        val outputs = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        val hp = outputs.firstOrNull {
            it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
            it.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
            it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
            it.type == AudioDeviceInfo.TYPE_USB_HEADSET ||
            (Build.VERSION.SDK_INT >= 31 && it.type == AudioDeviceInfo.TYPE_BLE_HEADSET)
        }
        return if (hp != null) {
            val name = hp.productName?.toString()?.takeIf { it.isNotBlank() } ?: "Casque / Bluetooth"
            "$name (Casque détecté — stéréo voix claires)"
        } else {
            "Sortie TV / Haut-parleurs"
        }
    }
}

object SubtitleParser {
    private val tagRegex = Regex("<[^>]+>|\\{[^}]+\\}")
    private val wsRegex = Regex("\\s+")

    fun cleanSubtitleText(raw: String): String {
        var s = tagRegex.replace(raw, " ")
        s = s.replace("&amp;", "&")
            .replace("&quot;", "\"")
            .replace("&#39;", "'")
            .replace("&apos;", "'")
            .replace("&lt;", "<")
            .replace("&gt;", ">")
            .replace("&nbsp;", " ")
            .replace("\\N", " ")
            .replace("\\n", " ")
        return wsRegex.replace(s, " ").trim()
    }

    fun parse(raw: String): List<SubtitleCue> {
        val normalized = raw.replace("\uFEFF", "").replace("\r\n", "\n").replace("\r", "\n")
        // Support complet ASS/SSA (fréquent sur les animés OpenSubtitles)
        if (normalized.contains("[Events]") || normalized.contains("Dialogue:")) {
            val ass = parseASS(normalized)
            if (ass.isNotEmpty()) return ass
        }
        val blocks = normalized.split("\n\n")
        val cues = mutableListOf<SubtitleCue>()
        var idx = 0
        for (block in blocks) {
            val lines = block.lines().map { it.trim() }.filter { it.isNotEmpty() }
            val timeIdx = lines.indexOfFirst { it.contains("-->") }
            if (timeIdx < 0) continue
            val parts = lines[timeIdx].split("-->")
            if (parts.size < 2) continue
            val start = parseTimestampMs(parts[0].trim()) ?: continue
            val end = parseTimestampMs(parts[1].trim().substringBefore(" ")) ?: continue
            if (end <= start) continue
            val text = cleanSubtitleText(lines.drop(timeIdx + 1).joinToString(" "))
            if (text.isEmpty()) continue
            cues.add(SubtitleCue(idx++, start, end, text))
        }
        return cues.sortedBy { it.startMs }
    }

    private fun parseASS(text: String): List<SubtitleCue> {
        val cues = mutableListOf<SubtitleCue>()
        var idx = 0
        for (rawLine in text.lineSequence()) {
            val line = rawLine.trim()
            if (!line.startsWith("Dialogue:")) continue
            val body = line.removePrefix("Dialogue:")
            val parts = body.split(",", limit = 10)
            if (parts.size < 10) continue
            val start = parseTimestampMs(parts[1].trim()) ?: continue
            val end = parseTimestampMs(parts[2].trim()) ?: continue
            if (end <= start) continue
            val cleaned = cleanSubtitleText(parts[9].replace("\\h", " "))
            if (cleaned.isEmpty()) continue
            cues.add(SubtitleCue(idx++, start, end, cleaned))
        }
        return cues.sortedBy { it.startMs }
    }

    private fun parseTimestampMs(raw: String): Long? {
        val clean = raw.replace(",", ".")
        val parts = clean.split(":")
        return when (parts.size) {
            3 -> {
                val h = parts[0].toLongOrNull() ?: return null
                val m = parts[1].toLongOrNull() ?: return null
                val s = parts[2].toDoubleOrNull() ?: return null
                (h * 3600 + m * 60) * 1000L + (s * 1000.0).toLong()
            }
            2 -> {
                val m = parts[0].toLongOrNull() ?: return null
                val s = parts[1].toDoubleOrNull() ?: return null
                (m * 60) * 1000L + (s * 1000.0).toLong()
            }
            else -> null
        }
    }
}

/**
 * Moteur de lecture vocale des sous-titres FR synchronisé pour Android & Android TV / Google TV :
 * - Équivalent exact de VoiceOver Apple via TalkBack Android (détection FEEDBACK_SPOKEN compatible Android TV !)
 * - Zéro coupure et zéro baisse de l'audio du film/anime (canal Accessibilité + pas de ducking)
 * - Ultra-réactif : lit aussi bien les sous-titres intégrés MKV (ExoPlayer onCues en direct) que les SRT/VTT externes (recherche binaire O(log n))
 * - Forcé en français (LocaleSpan(Locale.FRANCE) + TTS Locale.FRANCE)
 */
class TalkBackSubtitleEngine(private val context: Context) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var tts: TextToSpeech? = null
    private var ttsReady = false

    private var externalCues: List<SubtitleCue> = emptyList()
    private var lastSpokenKey: String = ""
    private var lastSpokenAtMs: Long = 0L
    private var announceView: TextView? = null

    var isReadingEnabled: Boolean = true
    var readMode: SubtitleReadMode = SubtitleReadMode.NEURAL
    var speechRate: Float = 1.05f
    var neuralVoiceId: String = "fr-FR-HenriNeural"
    var neuralVolume: Float = 0.65f
    var neuralRate: Float = 1.0f
    var offsetMs: Long = 0L

    private val neuralPool = Executors.newFixedThreadPool(3)
    private val neuralCacheLock = Any()
    private val neuralCache = object : LinkedHashMap<String, ByteArray>(96, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, ByteArray>?): Boolean = size > 80
    }
    private val neuralInFlight: MutableSet<String> = Collections.newSetFromMap(ConcurrentHashMap())
    private val neuralGen = AtomicInteger(0)
    private var activeMediaPlayer: MediaPlayer? = null
    private var activeLoudness: LoudnessEnhancer? = null

    fun applyNeuralVolume(vol: Float) {
        val clamped = vol.coerceIn(0.10f, 1.50f)
        neuralVolume = clamped
        mainHandler.post {
            try {
                val baseVol = clamped.coerceAtMost(1.0f)
                activeMediaPlayer?.setVolume(baseVol, baseVol)
                activeLoudness?.let { le ->
                    if (clamped > 1.01f) {
                        le.setTargetGain(((clamped - 1.0f) * 800f).toInt())
                        le.enabled = true
                    } else {
                        le.enabled = false
                    }
                }
            } catch (_: Exception) {}
        }
    }

    fun clearNeuralCache() {
        synchronized(neuralCacheLock) { neuralCache.clear() }
        neuralInFlight.clear()
    }

    fun resetSpokenTracking() {
        lastSpokenKey = ""
        lastSpokenNormalized = ""
        lastSpokenAtMs = 0L
    }

    init {
        initTts()
    }

    private fun initTts() {
        try {
            tts = TextToSpeech(context.applicationContext) { status ->
                if (status == TextToSpeech.SUCCESS) {
                    tts?.language = Locale.FRANCE
                    tts?.setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ASSISTANCE_ACCESSIBILITY)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                            .build()
                    )
                    ttsReady = true
                }
            }
        } catch (_: Exception) {
            ttsReady = false
        }
    }

    fun attachAnnounceView(view: TextView?) {
        announceView = view
        // CRITIQUE : ACCESSIBILITY_LIVE_REGION_NONE pour éviter la DOUBLE lecture TalkBack !
        // On passe uniquement par un seul appel ciblé `announceForAccessibility(frenchSpan)`.
        view?.accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_NONE
    }

    fun isTalkBackRunning(): Boolean {
        val am = context.getSystemService(Context.ACCESSIBILITY_SERVICE) as? AccessibilityManager ?: return false
        if (!am.isEnabled) return false
        if (am.isTouchExplorationEnabled) return true
        // CRITIQUE Android TV / Google TV : TalkBack TV utilise FEEDBACK_SPOKEN sans touchExploration !
        val spoken = am.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_SPOKEN)
        return spoken.isNotEmpty()
    }

    suspend fun loadExternalSubtitles(url: String): Int = withContext(Dispatchers.IO) {
        val raw = StremioClient.getString(url) ?: return@withContext 0
        val parsed = SubtitleParser.parse(raw)
        externalCues = parsed
        lastSpokenKey = ""
        parsed.size
    }

    fun clearExternalSubtitles() {
        externalCues = emptyList()
        lastSpokenKey = ""
        stopSpeaking()
    }

    val externalCuesCount: Int get() = externalCues.size

    /**
     * Recherche binaire ultra-rapide O(log n) pour les sous-titres externes SRT/VTT (appelée toutes les 80 ms).
     */
    fun resolveExternalSubtitleAt(positionMs: Long, isPlaying: Boolean): String {
        val cues = externalCues
        if (cues.isEmpty()) return ""
        if (!isPlaying) {
            stopSpeaking()
            return ""
        }
        val target = positionMs + offsetMs
        var low = 0
        var high = cues.size - 1
        var cand = -1
        while (low <= high) {
            val mid = (low + high) ushr 1
            if (cues[mid].startMs <= target) {
                cand = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        if (cand < 0) return ""
        for (i in cand downTo maxOf(0, cand - 2)) {
            val c = cues[i]
            if (target in c.startMs..c.endMs) {
                if (isReadingEnabled) {
                    if (readMode == SubtitleReadMode.NEURAL) {
                        prefetchUpcomingExternalNeuralTts(cues, i + 1)
                    }
                    speakUnique(key = "ext_${c.id}", text = c.text)
                }
                return c.text
            }
        }
        return ""
    }

    /**
     * Reçoit en temps réel chaque sous-titre intégré MKV (SRT / ASS / SSA / WebVTT) depuis ExoPlayer onCues().
     * Latence quasi nulle = réactivité identique à VoiceOver sur Apple TV !
     */
    fun onEmbeddedCueText(rawText: String, isPlaying: Boolean): String {
        val clean = SubtitleParser.cleanSubtitleText(rawText)
        if (clean.isEmpty()) return ""
        if (isPlaying && isReadingEnabled) {
            speakUnique(key = "emb_$clean", text = clean)
        }
        return clean
    }

    fun testFrenchVoice() {
        resetSpokenTracking()
        speakNow("Bonjour, la voix française HD Pinceflix est prête.", force = true)
    }

    fun stopSpeaking() {
        neuralGen.incrementAndGet()
        mainHandler.post {
            releaseActiveNeuralPlayer()
            try { tts?.stop() } catch (_: Exception) {}
        }
    }

    private fun releaseActiveNeuralPlayer() {
        try { activeLoudness?.release() } catch (_: Exception) {}
        activeLoudness = null
        try {
            activeMediaPlayer?.let { mp ->
                if (mp.isPlaying) mp.stop()
                mp.release()
            }
        } catch (_: Exception) {}
        activeMediaPlayer = null
    }

    fun release() {
        stopSpeaking()
        announceView = null
        try { neuralPool.shutdownNow() } catch (_: Exception) {}
        try {
            tts?.shutdown()
        } catch (_: Exception) {}
        tts = null
        ttsReady = false
    }

    private fun neuralCacheKey(text: String, voice: String, rate: Float): String =
        "$voice|${String.format(Locale.US, "%.2f", rate)}|$text"

    private fun fetchNeuralBytesBlocking(text: String, voice: String, rate: Float): ByteArray? {
        val key = neuralCacheKey(text, voice, rate)
        synchronized(neuralCacheLock) { neuralCache[key] }?.let { return it }
        return try {
            val encText = URLEncoder.encode(text, "UTF-8")
            val encVoice = URLEncoder.encode(voice, "UTF-8")
            val encRate = URLEncoder.encode(String.format(Locale.US, "%.2f", rate), "UTF-8")
            val conn = (URL("https://pinceflix-hls-v3.onrender.com/tts?text=$encText&voice=$encVoice&rate=$encRate").openConnection() as HttpURLConnection).apply {
                connectTimeout = 5000
                readTimeout = 8000
                setRequestProperty("User-Agent", "PinceflixAndroid/3.39")
            }
            if (conn.responseCode != 200) return null
            val data = conn.inputStream.use { it.readBytes() }
            if (data.size < 128) return null
            synchronized(neuralCacheLock) { neuralCache[key] = data }
            data
        } catch (_: Exception) {
            null
        }
    }

    private fun prefetchUpcomingExternalNeuralTts(cues: List<SubtitleCue>, fromIdx: Int) {
        if (neuralInFlight.size >= 4 || fromIdx >= cues.size) return
        val voice = neuralVoiceId.ifBlank { "fr-FR-HenriNeural" }
        val rate = neuralRate.coerceIn(0.75f, 1.50f)
        val endIdx = minOf(cues.size - 1, fromIdx + 3)
        for (i in fromIdx..endIdx) {
            if (neuralInFlight.size >= 4) break
            val txt = cues[i].text.trim()
            if (txt.isEmpty() || !txt.any { it.isLetterOrDigit() }) continue
            val key = neuralCacheKey(txt, voice, rate)
            val already = synchronized(neuralCacheLock) { neuralCache.containsKey(key) }
            if (already || !neuralInFlight.add(key)) continue
            neuralPool.execute {
                try {
                    fetchNeuralBytesBlocking(txt, voice, rate)
                } finally {
                    neuralInFlight.remove(key)
                }
            }
        }
    }

    private fun playMp3BytesOnMain(bytes: ByteArray) {
        releaseActiveNeuralPlayer()
        try {
            val ds = object : MediaDataSource() {
                override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
                    if (position >= bytes.size) return -1
                    val avail = (bytes.size - position).toInt().coerceAtMost(size)
                    System.arraycopy(bytes, position.toInt(), buffer, offset, avail)
                    return avail
                }
                override fun getSize(): Long = bytes.size.toLong()
                override fun close() {}
            }
            val mp = MediaPlayer().apply {
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                setDataSource(ds)
                prepare()
                val vol = neuralVolume.coerceIn(0.10f, 1.50f)
                val baseVol = vol.coerceAtMost(1.0f)
                setVolume(baseVol, baseVol)
                if (vol > 1.01f) {
                    try {
                        activeLoudness = LoudnessEnhancer(audioSessionId).apply {
                            setTargetGain(((vol - 1.0f) * 800f).toInt())
                            enabled = true
                        }
                    } catch (_: Exception) {}
                }
                setOnCompletionListener { player ->
                    if (activeMediaPlayer === player) releaseActiveNeuralPlayer()
                    else try { player.release() } catch (_: Exception) {}
                }
                setOnErrorListener { player, _, _ ->
                    if (activeMediaPlayer === player) releaseActiveNeuralPlayer()
                    else try { player.release() } catch (_: Exception) {}
                    true
                }
                start()
            }
            activeMediaPlayer = mp
        } catch (_: Exception) {
            releaseActiveNeuralPlayer()
        }
    }

    private fun speakNeuralAsync(text: String, force: Boolean) {
        val myGen = neuralGen.incrementAndGet()
        val voice = neuralVoiceId.ifBlank { "fr-FR-HenriNeural" }
        val rate = neuralRate.coerceIn(0.75f, 1.50f)
        val key = neuralCacheKey(text, voice, rate)
        val cached = synchronized(neuralCacheLock) { neuralCache[key] }
        if (cached != null) {
            mainHandler.post {
                if (myGen == neuralGen.get() && (force || isReadingEnabled)) {
                    playMp3BytesOnMain(cached)
                }
            }
            return
        }
        neuralPool.execute {
            val bytes = fetchNeuralBytesBlocking(text, voice, rate) ?: return@execute
            mainHandler.post {
                if (myGen == neuralGen.get() && (force || isReadingEnabled)) {
                    playMp3BytesOnMain(bytes)
                }
            }
        }
    }

    private var lastSpokenNormalized: String = ""

    private fun speakUnique(key: String, text: String) {
        val now = System.currentTimeMillis()
        val norm = text.trim().lowercase()
        if (!norm.any { it.isLetterOrDigit() }) return
        if ((key == lastSpokenKey || norm == lastSpokenNormalized) && (now - lastSpokenAtMs) < 4000L) return
        if (readMode == SubtitleReadMode.TALKBACK && (now - lastSpokenAtMs) < 250L) return
        lastSpokenKey = key
        lastSpokenNormalized = norm
        lastSpokenAtMs = now
        speakNow(text, force = false)
    }

    @Suppress("DEPRECATION")
    private fun speakNow(text: String, force: Boolean = false) {
        if (text.isBlank()) return
        if (readMode == SubtitleReadMode.NEURAL) {
            speakNeuralAsync(text, force)
            return
        }
        mainHandler.post {
            val frenchSpan = SpannableString(text).apply {
                setSpan(LocaleSpan(Locale.FRANCE), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
            val useTalkBack = (readMode == SubtitleReadMode.TALKBACK) && isTalkBackRunning()
            if (useTalkBack) {
                // UN SEUL appel announceForAccessibility (sans LIVE_REGION_ASSERTIVE sur view.text) = ZERO double lecture !
                val view = announceView
                if (view != null) {
                    view.announceForAccessibility(frenchSpan)
                } else if (ttsReady) {
                    speakViaTts(text)
                }
            } else if (readMode == SubtitleReadMode.TTS_FR || !isTalkBackRunning()) {
                if (ttsReady) {
                    speakViaTts(text)
                }
            }
        }
    }

    private fun speakViaTts(text: String) {
        try {
            tts?.language = Locale.FRANCE
            tts?.setSpeechRate(speechRate.coerceIn(0.6f, 2.0f))
            // QUEUE_FLUSH : zéro retard d'empilement entre deux répliques rapides !
            tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "pinceflix_sub_${System.nanoTime()}")
        } catch (_: Exception) {}
    }
}
