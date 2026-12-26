package com.pinceflix.app.data

import android.util.Xml
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.Request
import org.xmlpull.v1.XmlPullParser
import java.io.StringReader
import java.text.Normalizer
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlin.math.abs

data class TvEpgProgram(
    val title: String,
    val subTitle: String = "",
    val description: String = "",
    val category: String = "",
    val iconUrl: String? = null,
    val startMs: Long,
    val stopMs: Long
) {
    fun timeRangeLabel(): String {
        val fmt = SimpleDateFormat("HH:mm", Locale.FRANCE)
        return "${fmt.format(Date(startMs))} – ${fmt.format(Date(stopMs))}"
    }

    fun startTimeLabel(): String {
        val fmt = SimpleDateFormat("HH'h'mm", Locale.FRANCE)
        return fmt.format(Date(startMs))
    }

    fun endTimeLabel(): String {
        val fmt = SimpleDateFormat("HH'h'mm", Locale.FRANCE)
        return fmt.format(Date(stopMs))
    }

    fun shortRangeLabel(): String = "${startTimeLabel()} - ${endTimeLabel()}"

    fun progressFraction(nowMs: Long = System.currentTimeMillis()): Float {
        val dur = (stopMs - startMs).coerceAtLeast(1L)
        return ((nowMs - startMs).toFloat() / dur.toFloat()).coerceIn(0f, 1f)
    }

    fun remainingMinutes(nowMs: Long = System.currentTimeMillis()): Int {
        return (((stopMs - nowMs).coerceAtLeast(0L)) / 60_000L).toInt()
    }
}

data class TvChannelEpg(
    val channelName: String,
    val iconUrl: String? = null,
    val previous: TvEpgProgram? = null,
    val current: TvEpgProgram? = null,
    val next: TvEpgProgram? = null,
    val schedule: List<TvEpgProgram> = emptyList()
) {
    fun upcomingPrograms(nowMs: Long = System.currentTimeMillis()): List<TvEpgProgram> {
        val list = schedule.filter { it.stopMs > nowMs }.sortedBy { it.startMs }.take(12)
        if (list.isNotEmpty()) return list
        return listOfNotNull(current, next)
    }
}

data class TvOrganizedCatalog(
    val channels: List<TvChannelItem>,
    val categories: List<String>,
    val sportDisciplines: List<String>
)

object TvCatalogOrganizer {
    const val CAT_ESSENTIALS_FR = "🇫🇷 Essentielles FR"
    const val CAT_TNT = "📺 TNT & Généralistes"
    const val CAT_CINEMA = "🎬 Cinéma & Séries"
    const val CAT_SPORT = "⚽ Sport"
    const val CAT_INFO = "📰 Info & Actualités"
    const val CAT_DOCS = "🌍 Documentaires"
    const val CAT_KIDS = "🧸 Jeunesse & Animés"
    const val CAT_MUSIC = "🎵 Musique & Divertissement"
    const val CAT_ARAB = "🌍 Chaînes Arabes"
    const val CAT_US_UK = "🇺🇸 Chaînes US / UK"
    const val CAT_OTHER_INTL = "🌐 Internationales"

    val internationalCategories: Set<String> = setOf(CAT_ARAB, CAT_US_UK, CAT_OTHER_INTL)

    fun isFrenchHomeChannel(ch: TvChannelItem): Boolean =
        !internationalCategories.contains(ch.category) && ch.genres.none { internationalCategories.contains(it) }

    const val SPORT_ALL = "🏆 Tous les sports"
    const val SPORT_FOOT = "⚽ Football"
    const val SPORT_BASKET = "🏀 Basket & NBA"
    const val SPORT_TENNIS = "🎾 Tennis"
    const val SPORT_AUTO = "🏎️ Auto / F1 & Moto"
    const val SPORT_COMBAT = "🥊 Combat (MMA / UFC / Boxe)"
    const val SPORT_RUGBY = "🏉 Rugby"
    const val SPORT_OTHER = "🚴 Cyclisme, Golf & Autres"

    val allSportDisciplines: List<String> = listOf(
        SPORT_ALL,
        SPORT_FOOT,
        SPORT_BASKET,
        SPORT_TENNIS,
        SPORT_AUTO,
        SPORT_COMBAT,
        SPORT_RUGBY,
        SPORT_OTHER
    )

    private val priorityPatterns: List<Pair<Regex, Int>> = listOf(
        // TNT Officielle FR (1 à 27)
        Regex("\\btf1\\b(?!.*(series|films|1\\b))") to 1,
        Regex("\\bfrance\\s*2\\b|\\bfr2\\b") to 2,
        Regex("\\bfrance\\s*3\\b|\\bfr3\\b") to 3,
        Regex("\\bcanal\\s*\\+(?!.*(cinema|sport|foot|360|doc|kids|grand|series|box|decal|live))|\\bcanal\\s*plus\\b(?!.*(cinema|sport|foot|360|doc|kids|grand|series))") to 4,
        Regex("\\bfrance\\s*5\\b|\\bfr5\\b") to 5,
        Regex("\\bm6\\b(?!.*(music|boutique))") to 6,
        Regex("\\barte\\b") to 7,
        Regex("\\bc8\\b") to 8,
        Regex("\\bw9\\b") to 9,
        Regex("\\btmc\\b") to 10,
        Regex("\\btfx\\b|\\bnt1\\b") to 11,
        Regex("\\bnrj\\s*12\\b") to 12,
        Regex("\\blcp\\b|public\\s*senat") to 13,
        Regex("\\bfrance\\s*4\\b|\\bfr4\\b") to 14,
        Regex("\\bbfm\\s*tv\\b|\\bbfmtv\\b") to 15,
        Regex("\\bcnews\\b") to 16,
        Regex("\\bcstar\\b") to 17,
        Regex("\\bgulli\\b") to 18,
        Regex("\\bt18\\b|\\bnovo\\s*19\\b") to 19,
        Regex("tf1\\s*series") to 20,
        Regex("l\\s*'?\\s*equipe|equipe\\s*21") to 21,
        Regex("\\b6ter\\b") to 22,
        Regex("rmc\\s*story") to 23,
        Regex("rmc\\s*decouverte") to 24,
        Regex("cherie\\s*25") to 25,
        Regex("\\blci\\b") to 26,
        Regex("france\\s*info") to 27,
        // Bouquet Canal+
        Regex("canal\\s*\\+?\\s*grand\\s*ecran") to 30,
        Regex("canal\\s*\\+?\\s*box\\s*office") to 31,
        Regex("canal\\s*\\+?\\s*cinema") to 32,
        Regex("canal\\s*\\+?\\s*series") to 33,
        Regex("canal\\s*\\+?\\s*sport\\s*360") to 34,
        Regex("canal\\s*\\+?\\s*foot") to 35,
        Regex("canal\\s*\\+?\\s*sport(?!.*360)") to 36,
        Regex("canal\\s*\\+?\\s*doc") to 37,
        Regex("canal\\s*\\+?\\s*kids") to 38,
        Regex("canal\\s*\\+?\\s*live") to 39,
        // Sports FR majeurs
        Regex("bein\\s*sports?\\s*1\\b") to 40,
        Regex("bein\\s*sports?\\s*2\\b") to 41,
        Regex("bein\\s*sports?\\s*3\\b") to 42,
        Regex("bein\\s*sports?\\s*max") to 43,
        Regex("rmc\\s*sport\\s*1\\b") to 45,
        Regex("rmc\\s*sport\\s*2\\b") to 46,
        Regex("rmc\\s*sport\\s*live|rmc\\s*sport") to 47,
        Regex("dazn\\s*1\\b|dazn\\s*ligue") to 48,
        Regex("\\bdazn\\b") to 49,
        Regex("eurosport\\s*1\\b") to 50,
        Regex("eurosport\\s*2\\b") to 51,
        Regex("infosport") to 52,
        Regex("foot\\s*\\+|multisports") to 53,
        Regex("rugby\\s*\\+") to 54,
        Regex("golf\\s*\\+") to 55,
        Regex("automoto|auto\\s*moto") to 56,
        Regex("sport\\s*en\\s*france") to 57,
        Regex("equidia") to 58,
        // Cinéma & Séries FR
        Regex("\\bocs\\b") to 60,
        Regex("cine\\s*\\+?\\s*premier|cine\\s*\\+?\\s*frisson|cine\\s*\\+?\\s*emotion|cine\\s*\\+?\\s*famiz|cine\\s*\\+?\\s*classic|cine\\s*\\+?\\s*club|cine\\s*\\+") to 62,
        Regex("paramount|tcm\\s*cinema|action\\b|warner\\s*tv|syfy|13e?me?\\s*rue|polar\\s*\\+|serie\\s*club|teva|paris\\s*premiere|rtl9|ab1|novelas") to 65,
        // Documentaires FR
        Regex("national\\s*geo|nat\\s*geo|discovery|planete\\s*\\+|ushuaia|histoire|toute\\s*l\\s*histoire|animaux|science\\s*&?\\s*vie|chasse\\s*&?\\s*peche|trek|crime\\s*district|museum|voyage") to 72,
        // Jeunesse & Animés FR
        Regex("disney\\s*channel|disney\\s*junior|cartoon\\s*network|boomerang|boing|canal\\s*j|tiji|piwi|teletoon|nickelodeon|mangas|game\\s*one|j-?one") to 78,
        // Info & Musique FR
        Regex("euronews|france\\s*24|bfm\\s*business|tv5\\s*monde|mtv|nrj\\s*hits|m6\\s*music|trace|mezzo|rfm\\s*tv|melody|mcm|comedy\\s*central") to 84
    )

    private val tntRe = Regex("(?i)\\b(tf1|france\\s*[2345]|fr[2345]|canal\\s*\\+|canal\\s*plus|m6|arte|c8|w9|tmc|tfx|nt1|nrj\\s*12|lcp|public\\s*senat|bfm\\s*tv|bfmtv|cnews|cstar|gulli|t18|novo\\s*19|tf1\\s*series|l\\s*'?\\s*equipe|6ter|rmc\\s*story|rmc\\s*decouverte|cherie\\s*25|lci|france\\s*info|tv5|paris\\s*premiere|teva|rtl9|ab1)\\b")
    private val cinemaRe = Regex("(?i)(cine\\s*\\+|\\bocs\\b|canal\\s*\\+?\\s*(cinema|grand\\s*ecran|box\\s*office|series)|paramount|tcm|action\\b|warner|syfy|13e?me?\\s*rue|polar\\s*\\+|serie\\s*club|tf1\\s*series|novelas|film|cinema|movies?|series?|hollywood|altice\\s*studio|hbo|showtime|starz)")
    private val sportRe = Regex("(?i)(sport|bein|rmc\\s*sport|eurosport|dazn|l\\s*'?\\s*equipe|infosport|canal\\s*\\+?\\s*(foot|sport|live)|foot\\s*\\+|rugby\\s*\\+|golf\\s*\\+|automoto|auto\\s*moto|equidia|nba|nfl|nhl|mlb|ufc|mma|fight|boxe|boxing|tennis|f1|formula|motogp|motorsport|wwe|catch|cycling|cyclisme|espn|sky\\s*sport|bt\\s*sport|tnt\\s*sport|eleven|multisport|prime\\s*video\\s*ligue|ligue\\s*1|champions)")
    private val infoRe = Regex("(?i)(bfm|cnews|lci|france\\s*info|france\\s*24|euronews|lcp|public\\s*senat|news|info|actu|cnn|bbc\\s*world|al\\s*jazeera|bloomberg|cnbc|i24|africanews)")
    private val docRe = Regex("(?i)(doc|national\\s*geo|nat\\s*geo|discovery|planete|ushuaia|histoire|animaux|science\\s*&?\\s*vie|chasse|peche|trek|crime\\s*district|museum|voyage|rmc\\s*decouverte|rmc\\s*story|arte|france\\s*5|investigat|nature|geo)")
    private val kidsRe = Regex("(?i)(gulli|disney|cartoon|boomerang|boing|canal\\s*j|canal\\s*\\+?\\s*kids|tiji|piwi|teletoon|nickelodeon|nick\\s*jr|mangas|game\\s*one|j-?one|kids|jeunesse|junior|baby|toon|anime|france\\s*4)")
    private val musicRe = Regex("(?i)(music|musique|mtv|nrj\\s*hits|m6\\s*music|trace|mezzo|rfm\\s*tv|melody|mcm|cstar|hits|clubbing|concert|comedy\\s*central|bet\\b|e!|elle\\s*girl|divertissement)")

    private val footRe = Regex("(?i)(foot|soccer|bein|dazn|ligue\\s*1|canal\\s*\\+?\\s*(foot|sport|live)|rmc\\s*sport|l\\s*'?\\s*equipe|eurosport|infosport|multisport|champions|premier\\s*league|la\\s*liga|serie\\s*a|bundesliga|om\\s*tv|ol\\s*tv|psg|barca|real\\s*madrid|mutv|lfctv)")
    private val basketRe = Regex("(?i)(basket|nba|bein\\s*sports?\\s*[123]|bein\\s*sports?\\s*max|l\\s*'?\\s*equipe|sport\\s*en\\s*france|euroleague|skweek|dazn|canal\\s*\\+?\\s*sport)")
    private val tennisRe = Regex("(?i)(tennis|eurosport|bein\\s*sports?|l\\s*'?\\s*equipe|canal\\s*\\+?\\s*sport|wta|atp|roland|wimbledon)")
    private val autoRe = Regex("(?i)(f1|formula|moto|motogp|automoto|auto\\s*moto|canal\\s*\\+?\\s*sport|canal\\s*\\+?\\s*360|eurosport|motorsport|nascar|wrc|rally|racing|l\\s*'?\\s*equipe)")
    private val combatRe = Regex("(?i)(rmc\\s*sport|ufc|mma|boxe|boxing|fight|kombat|combat|dazn|wwe|catch|ab1|canal\\s*\\+?\\s*sport|l\\s*'?\\s*equipe|impact)")
    private val rugbyRe = Regex("(?i)(rugby|canal\\s*\\+(?!.*(cinema|kids|doc))|canal\\s*\\+?\\s*sport|bein\\s*sports?|eurosport|france\\s*[23]|tf1|l\\s*'?\\s*equipe|top\\s*14)")
    private val otherSportRe = Regex("(?i)(cycl|golf|equidia|hipp|cheval|turf|eurosport|l\\s*'?\\s*equipe|sport\\s*en\\s*france|extreme|nautical|voile|ski|hiver|hand|volley|athle|chasse|peche|olymp|esport|gaming)")

    private val combiningMarksRe = Regex("\\p{InCombiningDiacriticalMarks}+")
    private val prefixTagRe = Regex("^\\s*(\\[?[a-z]{2}\\]?\\s*[:|\\-/]+\\s*)+")
    private val qualityNoiseRe = Regex("\\b(fhd|uhd|4k|8k|hd|sd|hevc|h265|h264|vip|raw|backup|low|50fps|60fps|fr|france|french|multi|vf|vostfr|live|tv\\s*live)\\b")
    private val punctRe = Regex("[|\\[\\](){}_•·]+")
    private val spacesRe = Regex("\\s+")
    private val nonFrPrefixRe = Regex("^\\s*(\\[?(uk|us|usa|gb|en|es|esp|it|ita|de|ger|pt|por|nl|ar|ara|arb|arab|tr|tur|pl|ru|ro|al|be\\s*nl|ch\\s*de|ca\\s*en|br|mx|in|pk|gr|se|no|dk|fi|dz|ma|tn|eg|lb|sa|ae|qa|kw|iq|sy|jo|ps|ma\\s*ar|maghreb)\\]?\\s*[:|\\-/])")
    private val frPrefixRe = Regex("(?i)^\\s*(\\[?(fr|fra|france|french|tnt|be\\s*fr|ch\\s*fr|qc)\\]?\\s*[:|\\-/])")
    private val arabicScriptRe = Regex("[\\u0600-\\u06FF\\u0750-\\u077F]")
    private val arabTagRe = Regex("(?i)(^|\\[|\\b)(ar|ara|arb|arab|arabic|arabe|arabes|maghreb|maroc|morocco|algerie|algeria|tunisie|tunisia|egypt|egypte|saudi|qatar|emirat|uae|dubai|liban|lebanon|syria|iraq|jordan|kuwait|oman|bahrain|palestine|yemen|sudan|mbc\\s*[1-5]?|mbc\\s*(action|max|drama|bollywood|masr|iraq|persia)|rotana|osn|shahid|al\\s*jazeera|alarabiya|al\\s*arabiya|nessma|el\\s*hiwar|elhiwar|watania|echorouk|ennahar|el\\s*bilad|dzair|2m\\s*maroc|al\\s*aoula|arriadia|medi1|tamazight|samira\\s*tv|bahia|iqraa|nile|dmc|cbc|art\\s*aflam|art\\s*hekayat|bein\\s*sports?\\s*ar|bein\\s*ar|ssc\\s*sport|abu\\s*dhabi\\s*sport|alkass|al\\s*kass|kass\\s*sport|dubai\\s*sport|sharjah|ksa\\s*sport)(\\b|\\]|[:|\\-/]|$)")
    private val usUkTagRe = Regex("(?i)(^|\\[|\\b)(us|usa|uk|gb|gbr|en|eng|english|united\\s*states|united\\s*kingdom|ca\\s*en|canada\\s*en|au|aus|sky\\s*sports?|sky\\s*cinema|sky\\s*atlantic|bt\\s*sport|tnt\\s*sports?\\s*uk|bbc\\s*(one|two|three|four|news)|itv\\s*[1-4]?|channel\\s*4|channel\\s*5|espn|fox\\s*sports?|nbc\\s*sports?|cbs\\s*sports?|abc\\s*us|hbo\\s*us|showtime\\s*us|starz\\s*us|nfl\\s*network|nba\\s*tv|nhl\\s*network|mlb\\s*network|ufc\\s*(fight\\s*pass|ppv)|ppv\\s*live|dazn\\s*(uk|us)|premier\\s*sports?)(\\b|\\]|[:|\\-/]|$)")
    private val otherIntlTagRe = Regex("(?i)(^|\\[|\\b)(es|esp|spain|espagne|it|ita|italy|italie|de|ger|germany|allemagne|pt|por|portugal|nl|nld|holland|tr|tur|turkey|turquie|pl|pol|poland|ru|rus|russia|ro|rou|romania|al|alb|albania|be\\s*nl|vlaam|ch\\s*de|br|bra|brazil|mx|mex|mexico|in|ind|india|pk|pak|gr|gre|greece|se|swe|no|nor|dk|den|fi|fin|latino|latam|dazn\\s*(de|it|es)|movistar|sky\\s*(de|it)|rai\\s*[1-5]|mediaset|canale\\s*5|rtl\\s*de|prosieben|sat\\.?1|zdf|ard|sport\\s*tv\\s*pt|eleven\\s*pt|ziggo|viaplay)(\\b|\\]|[:|\\-/]|$)")
    private val frTagRe = Regex("(?i)(^|\\b|\\[)(fr|fra|france|french|francais|tnt|be\\s*fr|ch\\s*fr|qc|canal\\s*\\+|canal\\s*plus|tf1|m6|w9|tmc|tfx|c8|cstar|cnews|bfm|gulli|rmc|cherie\\s*25|6ter|lci|ocs|cine\\s*\\+|planete|equidia|ushuaia|teletoon|infosport|automoto|l\\s*'?\\s*equipe|france\\s*[2345]|france\\s*info|france\\s*24|arte|lcp|public\\s*senat|nrj\\s*12|nrj\\s*hits|paris\\s*premiere|teva|rtl9|ab1|serie\\s*club|polar\\s*\\+|13e?me?\\s*rue|comedie\\s*\\+|canal\\s*j|tiji|piwi|mangas|game\\s*one|j-?one|m6\\s*music|trace\\s*urban|mezzo|novelas|t18|novo\\s*19|tv5\\s*monde)(\\b|\\]|$)")
    private val frBoostRe = Regex("(?i)(^|\\[|\\b)(fr|fra|france|french|francais|tnt|be\\s*fr|ch\\s*fr)(\\b|\\]|[:|\\-/]|$)")

    private fun detectRegionCategory(rawName: String, rawNoAcc: String, catNoAcc: String, hay: String, prio: Int): String? {
        if (arabicScriptRe.containsMatchIn(rawName)) return CAT_ARAB
        if (frPrefixRe.containsMatchIn(rawNoAcc) || frPrefixRe.containsMatchIn(catNoAcc)) {
            if (arabTagRe.containsMatchIn(rawNoAcc)) return CAT_ARAB
            return null // Strictement FR
        }
        if (nonFrPrefixRe.containsMatchIn(rawNoAcc) || nonFrPrefixRe.containsMatchIn(catNoAcc)) {
            return when {
                arabTagRe.containsMatchIn(hay) -> CAT_ARAB
                usUkTagRe.containsMatchIn(hay) -> CAT_US_UK
                else -> CAT_OTHER_INTL
            }
        }
        if (arabTagRe.containsMatchIn(hay)) return CAT_ARAB
        if (frBoostRe.containsMatchIn(hay) || frTagRe.containsMatchIn(hay)) return null // Strictement FR
        if (usUkTagRe.containsMatchIn(hay)) return CAT_US_UK
        if (otherIntlTagRe.containsMatchIn(hay)) return CAT_OTHER_INTL
        // Chaîne sans aucun marqueur FR explicite : uniquement FR si chaîne française reconnue sans ambiguïté (prio < 100)
        return if (prio < 100) null else CAT_OTHER_INTL
    }

    fun stripAccents(raw: String): String {
        val norm = Normalizer.normalize(raw, Normalizer.Form.NFD)
        return combiningMarksRe.replace(norm, "")
    }

    fun cleanChannelName(raw: String): String {
        var s = stripAccents(raw).lowercase()
        s = prefixTagRe.replace(s, "")
        s = qualityNoiseRe.replace(s, " ")
        s = punctRe.replace(s, " ")
        return spacesRe.replace(s, " ").trim()
    }

    private fun computePriority(rawNoAcc: String, clean: String, catNoAcc: String): Int {
        for ((re, rank) in priorityPatterns) {
            if (re.containsMatchIn(clean) || re.containsMatchIn(rawNoAcc)) {
                val qualityBonus = when {
                    rawNoAcc.contains("4k") || rawNoAcc.contains("uhd") -> 0
                    rawNoAcc.contains("fhd") || rawNoAcc.contains("1080") -> 1
                    rawNoAcc.contains("hd") -> 2
                    rawNoAcc.contains("sd") || rawNoAcc.contains("low") -> 5
                    else -> 2
                }
                return rank * 10 + qualityBonus
            }
        }
        return if (frBoostRe.containsMatchIn("$rawNoAcc $catNoAcc")) 1000 else 5000
    }

    fun isFrenchChannel(ch: TvChannelItem): Boolean {
        val rawNoAcc = stripAccents(ch.name).lowercase()
        val catNoAcc = stripAccents(ch.category).lowercase()
        val hay = "$rawNoAcc $catNoAcc ${stripAccents(ch.genres.joinToString(" ")).lowercase()}"
        val prio = computePriority(rawNoAcc, cleanChannelName(ch.name), catNoAcc)
        return detectRegionCategory(ch.name, rawNoAcc, catNoAcc, hay, prio) == null
    }

    fun priorityScore(ch: TvChannelItem): Int =
        computePriority(stripAccents(ch.name).lowercase(), cleanChannelName(ch.name), stripAccents(ch.category).lowercase())

    fun organize(rawChannels: List<TvChannelItem>): TvOrganizedCatalog {
        data class IndexedChannel(val item: TvChannelItem, val prio: Int, val isFr: Boolean, val sortName: String)

        val enriched = ArrayList<IndexedChannel>(rawChannels.size)
        for (ch in rawChannels) {
            val rawNoAcc = stripAccents(ch.name).lowercase()
            val catNoAcc = stripAccents(ch.category).lowercase()
            val genresNoAcc = if (ch.genres.isEmpty()) "" else stripAccents(ch.genres.joinToString(" ")).lowercase()
            val hay = "$rawNoAcc $catNoAcc $genresNoAcc"
            val clean = cleanChannelName(ch.name)
            val prio = computePriority(rawNoAcc, clean, catNoAcc)
            val intlCategory = detectRegionCategory(ch.name, rawNoAcc, catNoAcc, hay, prio)
            val isFr = (intlCategory == null)

            if (!isFr) {
                // Chaîne non-FR (Arabe, US/UK ou Internationale) : strictement isolée dans sa section dédiée
                // (jamais mélangée dans Toutes FR ni dans Sport/Cinéma/Info FR, mais toujours trouvable dans Recherche TV !)
                val intlCat = intlCategory!!
                val cleanItem = ch.copy(category = intlCat, genres = listOf(intlCat))
                enriched.add(IndexedChannel(cleanItem, 9000 + prio, false, rawNoAcc))
                continue
            }

            val smartGenres = linkedSetOf<String>()
            if (prio < 900) smartGenres.add(CAT_ESSENTIALS_FR)
            if (tntRe.containsMatchIn(hay)) smartGenres.add(CAT_TNT)
            val isSport = sportRe.containsMatchIn(hay)
            if (isSport) smartGenres.add(CAT_SPORT)
            if (cinemaRe.containsMatchIn(hay)) smartGenres.add(CAT_CINEMA)
            if (infoRe.containsMatchIn(hay)) smartGenres.add(CAT_INFO)
            if (docRe.containsMatchIn(hay)) smartGenres.add(CAT_DOCS)
            if (kidsRe.containsMatchIn(hay)) smartGenres.add(CAT_KIDS)
            if (musicRe.containsMatchIn(hay)) smartGenres.add(CAT_MUSIC)
            if (smartGenres.isEmpty()) smartGenres.add(CAT_ESSENTIALS_FR)

            val sportDiscs = linkedSetOf<String>()
            if (isSport) {
                if (footRe.containsMatchIn(hay)) sportDiscs.add(SPORT_FOOT)
                if (basketRe.containsMatchIn(hay)) sportDiscs.add(SPORT_BASKET)
                if (tennisRe.containsMatchIn(hay)) sportDiscs.add(SPORT_TENNIS)
                if (autoRe.containsMatchIn(hay)) sportDiscs.add(SPORT_AUTO)
                if (combatRe.containsMatchIn(hay)) sportDiscs.add(SPORT_COMBAT)
                if (rugbyRe.containsMatchIn(hay)) sportDiscs.add(SPORT_RUGBY)
                if (otherSportRe.containsMatchIn(hay)) sportDiscs.add(SPORT_OTHER)
                if (sportDiscs.isEmpty()) sportDiscs.add(SPORT_OTHER)
            }

            val mergedGenres = (smartGenres + sportDiscs).distinct()
            val primaryCat = smartGenres.firstOrNull { it != CAT_ESSENTIALS_FR }
                ?: smartGenres.firstOrNull()
                ?: CAT_ESSENTIALS_FR

            enriched.add(IndexedChannel(ch.copy(category = primaryCat, genres = mergedGenres), prio, true, rawNoAcc))
        }

        val sorted = enriched
            .sortedWith(
                compareBy<IndexedChannel> { !it.isFr }
                    .thenBy { it.prio }
                    .thenBy { it.sortName }
            )
            .mapIndexed { idx, entry ->
                entry.item.copy(channelNumber = idx + 1)
            }

        val catCounts = HashSet<String>(32)
        val discCounts = HashSet<String>(16)
        for (ch in sorted) {
            if (ch.category.isNotBlank()) catCounts.add(ch.category)
            for (g in ch.genres) {
                catCounts.add(g)
                discCounts.add(g)
            }
        }

        val orderedMainCats = listOf(
            CAT_ESSENTIALS_FR,
            CAT_TNT,
            CAT_SPORT,
            CAT_CINEMA,
            CAT_INFO,
            CAT_DOCS,
            CAT_KIDS,
            CAT_MUSIC
        ).filter { catCounts.contains(it) }

        val separateIntlCats = listOf(
            CAT_ARAB,
            CAT_US_UK,
            CAT_OTHER_INTL
        ).filter { catCounts.contains(it) }

        val activeDisciplines = allSportDisciplines.filter { disc ->
            disc == SPORT_ALL || discCounts.contains(disc)
        }

        return TvOrganizedCatalog(
            channels = sorted,
            categories = orderedMainCats + separateIntlCats,
            sportDisciplines = activeDisciplines
        )
    }

    fun matchesSearch(ch: TvChannelItem, rawQuery: String): Boolean {
        val q = stripAccents(rawQuery).lowercase().trim()
        if (q.isEmpty()) return true
        val hay = stripAccents("${ch.channelNumber} ${ch.name} ${cleanChannelName(ch.name)} ${ch.category} ${ch.genres.joinToString(" ")}").lowercase()
        val tokens = spacesRe.split(q).filter { it.isNotBlank() }
        if (tokens.all { hay.contains(it) }) return true

        // Alias intelligents (ex. "f1", "ufc", "foot", "nba", "cine", "info", "tnt")
        val aliasCategory = when {
            q in listOf("foot", "football", "ligue 1", "ligue1", "soccer", "champions") -> SPORT_FOOT
            q in listOf("basket", "nba") -> SPORT_BASKET
            q in listOf("tennis", "roland") -> SPORT_TENNIS
            q in listOf("f1", "formule 1", "moto", "motogp", "auto") -> SPORT_AUTO
            q in listOf("ufc", "mma", "boxe", "combat", "catch") -> SPORT_COMBAT
            q in listOf("rugby", "top 14", "top14") -> SPORT_RUGBY
            q in listOf("golf", "cyclisme", "velo", "tour de france", "cheval") -> SPORT_OTHER
            q in listOf("sport", "sports") -> CAT_SPORT
            q in listOf("tnt") -> CAT_TNT
            q in listOf("film", "films", "cine", "cinema") -> CAT_CINEMA
            q in listOf("info", "news", "actu", "actualite") -> CAT_INFO
            q in listOf("doc", "docu", "documentaire") -> CAT_DOCS
            q in listOf("enfant", "jeunesse", "kids", "anime", "dessin") -> CAT_KIDS
            q in listOf("musique", "music") -> CAT_MUSIC
            else -> null
        }
        return aliasCategory != null && (ch.category == aliasCategory || ch.genres.contains(aliasCategory))
    }
}

object TvEpgService {
    private const val TNT_XMLTV_URL = "https://xmltvfr.fr/xmltv/xmltv_tnt.xml"
    private const val FULL_XMLTV_URL = "https://xmltvfr.fr/xmltv/xmltv_fr.xml"
    private const val CACHE_TTL_MS = 25 * 60 * 1000L

    @Volatile private var cachedAtMs: Long = 0L
    @Volatile private var fullLoaded: Boolean = false
    @Volatile private var cachedChannels: Map<String, TvChannelEpg> = emptyMap()
    @Volatile private var cachedLogos: Map<String, String> = emptyMap()
    private val nonAlnumRe = Regex("[^a-z0-9]")
    private val normKeyCache = java.util.concurrent.ConcurrentHashMap<String, String>()
    private val epgHitCache = java.util.concurrent.ConcurrentHashMap<String, Any>()
    private val logoHitCache = java.util.concurrent.ConcurrentHashMap<String, String>()
    private val MISS_SENTINEL = Any()

    fun normalizeKey(raw: String): String {
        normKeyCache[raw]?.let { return it }
        var s = TvCatalogOrganizer.cleanChannelName(raw)
        s = s.replace("+", "plus")
        s = s.replace("&", "et")
        s = nonAlnumRe.replace(s, "")
        val res = when {
            s == "fr2" || s == "france2tv" -> "france2"
            s == "fr3" || s == "france3tv" -> "france3"
            s == "fr4" || s == "france4tv" -> "france4"
            s == "fr5" || s == "france5tv" -> "france5"
            s == "cplus" || s == "canal" -> "canalplus"
            s == "lachainelequipe" || s == "lequipe21" || s == "equipe" || s == "equipe21" -> "lequipe"
            s == "bfm" -> "bfmtv"
            s == "nt1" -> "tfx"
            s == "tf1seriesfilms" || s == "tf1seriesetfilms" -> "tf1seriesfilms"
            s == "lachaineparlementaire" || s == "lcppublicsenat" -> "lcp"
            s.startsWith("beinsport") && !s.startsWith("beinsports") -> s.replaceFirst("beinsport", "beinsports")
            else -> s
        }
        if (normKeyCache.size < 4000) normKeyCache[raw] = res
        return res
    }

    fun findEpgForChannel(channelName: String, map: Map<String, TvChannelEpg> = cachedChannels): TvChannelEpg? {
        if (map.isEmpty()) return null
        val cacheKey = "${map.size}:$channelName"
        epgHitCache[cacheKey]?.let { return if (it === MISS_SENTINEL) null else it as TvChannelEpg }
        val key = normalizeKey(channelName)
        if (key.isEmpty()) return null
        val hit = map[key]
            ?: map.entries.firstOrNull { (k, _) ->
                k.length >= 3 && (key == k || (key.startsWith(k) && key.length - k.length <= 4) || (k.startsWith(key) && k.length - key.length <= 4))
            }?.value
            ?: map.entries.firstOrNull { (k, _) ->
                k.length >= 5 && (key.contains(k) || k.contains(key))
            }?.value
        if (epgHitCache.size < 4000) epgHitCache[cacheKey] = hit ?: MISS_SENTINEL
        return hit
    }

    fun findBestLogoForChannel(channelName: String): String? {
        if (cachedLogos.isEmpty()) return null
        logoHitCache[channelName]?.let { return it.ifEmpty { null } }
        val key = normalizeKey(channelName)
        if (key.isEmpty()) return null
        val hit = cachedLogos[key]
            ?: cachedLogos.entries.firstOrNull { (k, _) ->
                k.length >= 3 && (key == k || (key.startsWith(k) && key.length - k.length <= 3))
            }?.value
        if (logoHitCache.size < 4000) logoHitCache[channelName] = hit ?: ""
        return hit
    }

    suspend fun loadEpg(includeFullCatalog: Boolean = true): Map<String, TvChannelEpg> = withContext(Dispatchers.IO) {
        val now = System.currentTimeMillis()
        if (cachedChannels.isNotEmpty() && (now - cachedAtMs) < CACHE_TTL_MS && (!includeFullCatalog || fullLoaded)) {
            return@withContext refreshTimePointers(cachedChannels, now)
        }
        val url = if (includeFullCatalog) FULL_XMLTV_URL else TNT_XMLTV_URL
        val parsed = fetchAndParseXmltv(url, now)
        if (parsed.first.isNotEmpty()) {
            val merged = cachedChannels.toMutableMap()
            merged.putAll(parsed.first)
            val mergedLogos = cachedLogos.toMutableMap()
            mergedLogos.putAll(parsed.second)
            cachedChannels = merged
            cachedLogos = mergedLogos
            epgHitCache.clear()
            logoHitCache.clear()
            cachedAtMs = now
            if (includeFullCatalog) fullLoaded = true
        } else if (includeFullCatalog && cachedChannels.isEmpty()) {
            val fallback = fetchAndParseXmltv(TNT_XMLTV_URL, now)
            if (fallback.first.isNotEmpty()) {
                cachedChannels = fallback.first
                cachedLogos = fallback.second
                epgHitCache.clear()
                logoHitCache.clear()
                cachedAtMs = now
            }
        }
        refreshTimePointers(cachedChannels, System.currentTimeMillis())
    }

    fun refreshTimePointers(source: Map<String, TvChannelEpg>, nowMs: Long = System.currentTimeMillis()): Map<String, TvChannelEpg> {
        if (source.isEmpty()) return emptyMap()
        return source.mapValues { (_, entry) ->
            val sorted = entry.schedule
            val curIdx = sorted.indexOfFirst { nowMs in it.startMs until it.stopMs }
            val current = if (curIdx >= 0) sorted[curIdx] else null
            val previous = when {
                curIdx > 0 -> sorted[curIdx - 1]
                else -> sorted.lastOrNull { it.stopMs <= nowMs }
            }
            val next = when {
                curIdx >= 0 && curIdx + 1 < sorted.size -> sorted[curIdx + 1]
                else -> sorted.firstOrNull { it.startMs >= nowMs }
            }
            entry.copy(previous = previous, current = current, next = next)
        }
    }

    private fun fetchAndParseXmltv(url: String, nowMs: Long): Pair<Map<String, TvChannelEpg>, Map<String, String>> {
        return try {
            val req = Request.Builder()
                .url(url)
                .header("Accept", "application/xml, text/xml, */*")
                .build()
            StremioClient.http.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) return Pair(emptyMap(), emptyMap())
                val bodyStream = resp.body?.byteStream() ?: return Pair(emptyMap(), emptyMap())
                parseXmltvStream(bodyStream, nowMs)
            }
        } catch (_: Exception) {
            Pair(emptyMap(), emptyMap())
        }
    }

    private fun parseXmltvStream(input: java.io.InputStream, nowMs: Long): Pair<Map<String, TvChannelEpg>, Map<String, String>> {
        val windowStart = nowMs - 4 * 3600_000L
        val windowEnd = nowMs + 14 * 3600_000L

        val idToNames = mutableMapOf<String, MutableList<String>>()
        val idToDisplay = mutableMapOf<String, String>()
        val idToIcon = mutableMapOf<String, String>()
        val idToPrograms = mutableMapOf<String, MutableList<TvEpgProgram>>()

        val parser = Xml.newPullParser()
        parser.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, false)
        parser.setInput(input, "UTF-8")

        var inChannelId: String? = null
        var inProgChannelId: String? = null
        var progStartMs = 0L
        var progStopMs = 0L
        var progTitle = ""
        var progSubTitle = ""
        var progDesc = ""
        var progCat = ""
        var progIconUrl: String? = null
        var keepProg = false

        var eventType = parser.eventType
        while (eventType != XmlPullParser.END_DOCUMENT) {
            when (eventType) {
                XmlPullParser.START_TAG -> {
                    when (parser.name) {
                        "channel" -> {
                            inChannelId = parser.getAttributeValue(null, "id")
                        }
                        "display-name" -> {
                            if (inChannelId != null) {
                                val txt = safeNextText(parser).trim()
                                if (txt.isNotEmpty()) {
                                    idToNames.getOrPut(inChannelId) { mutableListOf() }.add(txt)
                                    if (!idToDisplay.containsKey(inChannelId)) idToDisplay[inChannelId] = txt
                                }
                            }
                        }
                        "icon" -> {
                            val src = parser.getAttributeValue(null, "src")?.trim()
                            if (!src.isNullOrEmpty()) {
                                if (inChannelId != null && !idToIcon.containsKey(inChannelId)) {
                                    idToIcon[inChannelId] = src
                                } else if (keepProg && progIconUrl == null) {
                                    progIconUrl = src
                                }
                            }
                        }
                        "programme" -> {
                            val chId = parser.getAttributeValue(null, "channel")
                            val startRaw = parser.getAttributeValue(null, "start")
                            val stopRaw = parser.getAttributeValue(null, "stop")
                            val sMs = parseXmltvTime(startRaw)
                            val eMs = parseXmltvTime(stopRaw)
                            if (chId != null && sMs > 0L && eMs > sMs && eMs >= windowStart && sMs <= windowEnd) {
                                inProgChannelId = chId
                                progStartMs = sMs
                                progStopMs = eMs
                                progTitle = ""
                                progSubTitle = ""
                                progDesc = ""
                                progCat = ""
                                progIconUrl = null
                                keepProg = true
                            } else {
                                keepProg = false
                                inProgChannelId = null
                            }
                        }
                        "title" -> {
                            if (keepProg && progTitle.isEmpty()) {
                                progTitle = safeNextText(parser).trim()
                            }
                        }
                        "sub-title" -> {
                            if (keepProg && progSubTitle.isEmpty()) {
                                progSubTitle = safeNextText(parser).trim().take(120)
                            }
                        }
                        "desc" -> {
                            if (keepProg && progDesc.isEmpty()) {
                                progDesc = safeNextText(parser).trim().take(280)
                            }
                        }
                        "category" -> {
                            if (keepProg && progCat.isEmpty()) {
                                progCat = safeNextText(parser).trim()
                            }
                        }
                    }
                }
                XmlPullParser.END_TAG -> {
                    when (parser.name) {
                        "channel" -> inChannelId = null
                        "programme" -> {
                            if (keepProg && inProgChannelId != null && progTitle.isNotEmpty()) {
                                idToPrograms.getOrPut(inProgChannelId) { mutableListOf() }.add(
                                    TvEpgProgram(
                                        title = progTitle,
                                        subTitle = progSubTitle,
                                        description = progDesc,
                                        category = progCat,
                                        iconUrl = progIconUrl,
                                        startMs = progStartMs,
                                        stopMs = progStopMs
                                    )
                                )
                            }
                            keepProg = false
                            inProgChannelId = null
                        }
                    }
                }
            }
            eventType = parser.next()
        }

        val epgByNormKey = mutableMapOf<String, TvChannelEpg>()
        val logoByNormKey = mutableMapOf<String, String>()

        for ((chId, names) in idToNames) {
            val progs = idToPrograms[chId]?.sortedBy { it.startMs } ?: emptyList()
            val display = idToDisplay[chId] ?: names.firstOrNull() ?: chId
            val icon = idToIcon[chId]
            val entry = TvChannelEpg(
                channelName = display,
                iconUrl = icon,
                schedule = progs
            )
            val allKeys = (names + listOf(chId.substringBefore("."))).map { normalizeKey(it) }.filter { it.isNotEmpty() }.distinct()
            for (k in allKeys) {
                if (icon != null && !logoByNormKey.containsKey(k)) logoByNormKey[k] = icon
                if (progs.isNotEmpty() && !epgByNormKey.containsKey(k)) epgByNormKey[k] = entry
            }
        }
        return Pair(refreshTimePointers(epgByNormKey, nowMs), logoByNormKey)
    }

    private fun safeNextText(parser: XmlPullParser): String {
        return try {
            parser.nextText() ?: ""
        } catch (_: Exception) {
            ""
        }
    }

    private fun parseXmltvTime(raw: String?): Long {
        if (raw.isNullOrBlank()) return 0L
        val trimmed = raw.trim()
        // Format: 20261224065500 +0100 ou 20261224065500
        return try {
            if (trimmed.length >= 19) {
                val fmt = SimpleDateFormat("yyyyMMddHHmmss Z", Locale.US)
                fmt.parse(trimmed.take(20))?.time ?: 0L
            } else {
                val fmt = SimpleDateFormat("yyyyMMddHHmmss", Locale.US)
                fmt.timeZone = TimeZone.getTimeZone("Europe/Paris")
                fmt.parse(trimmed.take(14))?.time ?: 0L
            }
        } catch (_: Exception) {
            0L
        }
    }
}
