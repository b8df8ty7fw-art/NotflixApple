import Foundation

struct TvEpgProgram: Identifiable, Hashable {
    var id: String { "\(Int(startTime))_\(title)" }
    let title: String
    let subTitle: String
    let description: String
    let category: String
    let iconUrl: String?
    let startTime: TimeInterval
    let stopTime: TimeInterval

    func timeRangeLabel() -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "fr_FR")
        fmt.dateFormat = "HH:mm"
        return "\(fmt.string(from: Date(timeIntervalSince1970: startTime))) – \(fmt.string(from: Date(timeIntervalSince1970: stopTime)))"
    }

    func startTimeLabel() -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "fr_FR")
        fmt.dateFormat = "HH'h'mm"
        return fmt.string(from: Date(timeIntervalSince1970: startTime))
    }

    func endTimeLabel() -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "fr_FR")
        fmt.dateFormat = "HH'h'mm"
        return fmt.string(from: Date(timeIntervalSince1970: stopTime))
    }

    func shortRangeLabel() -> String {
        "\(startTimeLabel()) - \(endTimeLabel())"
    }

    func progressFraction(now: TimeInterval = Date().timeIntervalSince1970) -> Double {
        let dur = max(1.0, stopTime - startTime)
        return min(1.0, max(0.0, (now - startTime) / dur))
    }

    func remainingMinutes(now: TimeInterval = Date().timeIntervalSince1970) -> Int {
        Int(max(0.0, stopTime - now) / 60.0)
    }
}

struct TvChannelEpg {
    let channelName: String
    let iconUrl: String?
    let previous: TvEpgProgram?
    let current: TvEpgProgram?
    let next: TvEpgProgram?
    let schedule: [TvEpgProgram]

    func upcomingPrograms(now: TimeInterval = Date().timeIntervalSince1970) -> [TvEpgProgram] {
        let list = schedule.filter { $0.stopTime > now }.sorted { $0.startTime < $1.startTime }
        if !list.isEmpty { return Array(list.prefix(12)) }
        return [current, next].compactMap { $0 }
    }
}

struct TvOqeeBadgeInfo {
    let logoUrl: String?
    let isLightBg: Bool
    let ringColorHex: UInt32
}

struct TvOrganizedCatalog {
    let channels: [TvChannelItem]
    let categories: [String]
    let sportDisciplines: [String]
}

enum TvCatalogOrganizer {
    static let catEssentialsFr = "🇫🇷 Essentielles FR"
    static let catTnt = "📺 TNT & Généralistes"
    static let catCinema = "🎬 Cinéma & Séries"
    static let catSport = "⚽ Sport"
    static let catInfo = "📰 Info & Actualités"
    static let catDocs = "🌍 Documentaires"
    static let catKids = "🧸 Jeunesse & Animés"
    static let catMusic = "🎵 Musique & Divertissement"
    static let catArab = "🌍 Chaînes Arabes"
    static let catUsUk = "🇺🇸 Chaînes US / UK"
    static let catOtherIntl = "🌐 Internationales"

    static let internationalCategories: Set<String> = [catArab, catUsUk, catOtherIntl]

    static func isFrenchHomeChannel(_ ch: TvChannelItem) -> Bool {
        !internationalCategories.contains(ch.category) && !ch.genres.contains(where: { internationalCategories.contains($0) })
    }

    static let sportAll = "🏆 Tous les sports"
    static let sportFoot = "⚽ Football"
    static let sportBasket = "🏀 Basket & NBA"
    static let sportTennis = "🎾 Tennis"
    static let sportAuto = "🏎️ Auto / F1 & Moto"
    static let sportCombat = "🥊 Combat (MMA / UFC / Boxe)"
    static let sportRugby = "🏉 Rugby"
    static let sportOther = "🚴 Cyclisme, Golf & Autres"

    static let allSportDisciplines: [String] = [
        sportAll, sportFoot, sportBasket, sportTennis, sportAuto, sportCombat, sportRugby, sportOther
    ]

    private static let priorityPatterns: [(NSRegularExpression, Int)] = {
        let defs: [(String, Int)] = [
            ("\\btf1\\b(?!.*(series|films|1\\b))", 1),
            ("\\bfrance\\s*2\\b|\\bfr2\\b", 2),
            ("\\bfrance\\s*3\\b|\\bfr3\\b", 3),
            ("\\bcanal\\s*\\+(?!.*(cinema|sport|foot|360|doc|kids|grand|series|box|decal|live))|\\bcanal\\s*plus\\b(?!.*(cinema|sport|foot|360|doc|kids|grand|series))", 4),
            ("\\bfrance\\s*5\\b|\\bfr5\\b", 5),
            ("\\bm6\\b(?!.*(music|boutique))", 6),
            ("\\barte\\b", 7),
            ("\\bc8\\b", 8),
            ("\\bw9\\b", 9),
            ("\\btmc\\b", 10),
            ("\\btfx\\b|\\bnt1\\b", 11),
            ("\\bnrj\\s*12\\b", 12),
            ("\\blcp\\b|public\\s*senat", 13),
            ("\\bfrance\\s*4\\b|\\bfr4\\b", 14),
            ("\\bbfm\\s*tv\\b|\\bbfmtv\\b", 15),
            ("\\bcnews\\b", 16),
            ("\\bcstar\\b", 17),
            ("\\bgulli\\b", 18),
            ("\\bt18\\b|\\bnovo\\s*19\\b", 19),
            ("tf1\\s*series", 20),
            ("l\\s*'?\\s*equipe|equipe\\s*21", 21),
            ("\\b6ter\\b", 22),
            ("rmc\\s*story", 23),
            ("rmc\\s*decouverte", 24),
            ("cherie\\s*25", 25),
            ("\\blci\\b", 26),
            ("france\\s*info", 27),
            ("canal\\s*\\+?\\s*grand\\s*ecran", 30),
            ("canal\\s*\\+?\\s*box\\s*office", 31),
            ("canal\\s*\\+?\\s*cinema", 32),
            ("canal\\s*\\+?\\s*series", 33),
            ("canal\\s*\\+?\\s*sport\\s*360", 34),
            ("canal\\s*\\+?\\s*foot", 35),
            ("canal\\s*\\+?\\s*sport(?!.*360)", 36),
            ("canal\\s*\\+?\\s*doc", 37),
            ("canal\\s*\\+?\\s*kids", 38),
            ("canal\\s*\\+?\\s*live", 39),
            ("bein\\s*sports?\\s*1\\b", 40),
            ("bein\\s*sports?\\s*2\\b", 41),
            ("bein\\s*sports?\\s*3\\b", 42),
            ("bein\\s*sports?\\s*max", 43),
            ("rmc\\s*sport\\s*1\\b", 45),
            ("rmc\\s*sport\\s*2\\b", 46),
            ("rmc\\s*sport\\s*live|rmc\\s*sport", 47),
            ("dazn\\s*1\\b|dazn\\s*ligue", 48),
            ("\\bdazn\\b", 49),
            ("eurosport\\s*1\\b", 50),
            ("eurosport\\s*2\\b", 51),
            ("infosport", 52),
            ("foot\\s*\\+|multisports", 53),
            ("rugby\\s*\\+", 54),
            ("golf\\s*\\+", 55),
            ("automoto|auto\\s*moto", 56),
            ("sport\\s*en\\s*france", 57),
            ("equidia", 58),
            ("\\bocs\\b", 60),
            ("cine\\s*\\+?\\s*premier|cine\\s*\\+?\\s*frisson|cine\\s*\\+?\\s*emotion|cine\\s*\\+?\\s*famiz|cine\\s*\\+?\\s*classic|cine\\s*\\+?\\s*club|cine\\s*\\+", 62),
            ("paramount|tcm\\s*cinema|action\\b|warner\\s*tv|syfy|13e?me?\\s*rue|polar\\s*\\+|serie\\s*club|teva|paris\\s*premiere|rtl9|ab1|novelas", 65),
            ("national\\s*geo|nat\\s*geo|discovery|planete\\s*\\+|ushuaia|histoire|toute\\s*l\\s*histoire|animaux|science\\s*&?\\s*vie|chasse\\s*&?\\s*peche|trek|crime\\s*district|museum|voyage", 72),
            ("disney\\s*channel|disney\\s*junior|cartoon\\s*network|boomerang|boing|canal\\s*j|tiji|piwi|teletoon|nickelodeon|mangas|game\\s*one|j-?one", 78),
            ("euronews|france\\s*24|bfm\\s*business|tv5\\s*monde|mtv|nrj\\s*hits|m6\\s*music|trace|mezzo|rfm\\s*tv|melody|mcm|comedy\\s*central", 84)
        ]
        return defs.compactMap { pat, rank in
            guard let re = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) else { return nil }
            return (re, rank)
        }
    }()

    private static func makeRe(_ pattern: String) -> NSRegularExpression {
        (try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])) ?? NSRegularExpression()
    }

    private static let tntRe = makeRe("\\b(tf1|france\\s*[2345]|fr[2345]|canal\\s*\\+|canal\\s*plus|m6|arte|c8|w9|tmc|tfx|nt1|nrj\\s*12|lcp|public\\s*senat|bfm\\s*tv|bfmtv|cnews|cstar|gulli|t18|novo\\s*19|tf1\\s*series|l\\s*'?\\s*equipe|6ter|rmc\\s*story|rmc\\s*decouverte|cherie\\s*25|lci|france\\s*info|tv5|paris\\s*premiere|teva|rtl9|ab1)\\b")
    private static let cinemaRe = makeRe("(cine\\s*\\+|\\bocs\\b|canal\\s*\\+?\\s*(cinema|grand\\s*ecran|box\\s*office|series)|paramount|tcm|action\\b|warner|syfy|13e?me?\\s*rue|polar\\s*\\+|serie\\s*club|tf1\\s*series|novelas|film|cinema|movies?|series?|hollywood|altice\\s*studio|hbo|showtime|starz)")
    private static let sportRe = makeRe("(sport|bein|rmc\\s*sport|eurosport|dazn|l\\s*'?\\s*equipe|infosport|canal\\s*\\+?\\s*(foot|sport|live)|foot\\s*\\+|rugby\\s*\\+|golf\\s*\\+|automoto|auto\\s*moto|equidia|nba|nfl|nhl|mlb|ufc|mma|fight|boxe|boxing|tennis|f1|formula|motogp|motorsport|wwe|catch|cycling|cyclisme|espn|sky\\s*sport|bt\\s*sport|tnt\\s*sport|eleven|multisport|prime\\s*video\\s*ligue|ligue\\s*1|champions)")
    private static let infoRe = makeRe("(bfm|cnews|lci|france\\s*info|france\\s*24|euronews|lcp|public\\s*senat|news|info|actu|cnn|bbc\\s*world|al\\s*jazeera|bloomberg|cnbc|i24|africanews)")
    private static let docRe = makeRe("(doc|national\\s*geo|nat\\s*geo|discovery|planete|ushuaia|histoire|animaux|science\\s*&?\\s*vie|chasse|peche|trek|crime\\s*district|museum|voyage|rmc\\s*decouverte|rmc\\s*story|arte|france\\s*5|investigat|nature|geo)")
    private static let kidsRe = makeRe("(gulli|disney|cartoon|boomerang|boing|canal\\s*j|canal\\s*\\+?\\s*kids|tiji|piwi|teletoon|nickelodeon|nick\\s*jr|mangas|game\\s*one|j-?one|kids|jeunesse|junior|baby|toon|anime|france\\s*4)")
    private static let musicRe = makeRe("(music|musique|mtv|nrj\\s*hits|m6\\s*music|trace|mezzo|rfm\\s*tv|melody|mcm|cstar|hits|clubbing|concert|comedy\\s*central|bet\\b|e!|elle\\s*girl|divertissement)")

    private static let footRe = makeRe("(foot|soccer|bein|dazn|ligue\\s*1|canal\\s*\\+?\\s*(foot|sport|live)|rmc\\s*sport|l\\s*'?\\s*equipe|eurosport|infosport|multisport|champions|premier\\s*league|la\\s*liga|serie\\s*a|bundesliga|om\\s*tv|ol\\s*tv|psg|barca|real\\s*madrid|mutv|lfctv)")
    private static let basketRe = makeRe("(basket|nba|bein\\s*sports?\\s*[123]|bein\\s*sports?\\s*max|l\\s*'?\\s*equipe|sport\\s*en\\s*france|euroleague|skweek|dazn|canal\\s*\\+?\\s*sport)")
    private static let tennisRe = makeRe("(tennis|eurosport|bein\\s*sports?|l\\s*'?\\s*equipe|canal\\s*\\+?\\s*sport|wta|atp|roland|wimbledon)")
    private static let autoRe = makeRe("(f1|formula|moto|motogp|automoto|auto\\s*moto|canal\\s*\\+?\\s*sport|canal\\s*\\+?\\s*360|eurosport|motorsport|nascar|wrc|rally|racing|l\\s*'?\\s*equipe)")
    private static let combatRe = makeRe("(rmc\\s*sport|ufc|mma|boxe|boxing|fight|kombat|combat|dazn|wwe|catch|ab1|canal\\s*\\+?\\s*sport|l\\s*'?\\s*equipe|impact)")
    private static let rugbyRe = makeRe("(rugby|canal\\s*\\+(?!.*(cinema|kids|doc))|canal\\s*\\+?\\s*sport|bein\\s*sports?|eurosport|france\\s*[23]|tf1|l\\s*'?\\s*equipe|top\\s*14)")
    private static let otherSportRe = makeRe("(cycl|golf|equidia|hipp|cheval|turf|eurosport|l\\s*'?\\s*equipe|sport\\s*en\\s*france|extreme|nautical|voile|ski|hiver|hand|volley|athle|chasse|peche|olymp|esport|gaming)")

    private static let nonFrPrefixRe = makeRe("^\\s*(\\[?(uk|us|usa|gb|en|es|esp|it|ita|de|ger|pt|por|nl|ar|ara|arb|arab|tr|tur|pl|ru|ro|al|be\\s*nl|ch\\s*de|ca\\s*en|br|mx|in|pk|gr|se|no|dk|fi|dz|ma|tn|eg|lb|sa|ae|qa|kw|iq|sy|jo|ps|ma\\s*ar|maghreb)\\]?\\s*[:|\\-/])")
    private static let frPrefixRe = makeRe("^\\s*(\\[?(fr|fra|france|french|tnt|be\\s*fr|ch\\s*fr|qc)\\]?\\s*[:|\\-/])")
    private static let arabicScriptRe = makeRe("[\\u0600-\\u06FF\\u0750-\\u077F]")
    private static let arabTagRe = makeRe("(^|\\[|\\b)(ar|ara|arb|arab|arabic|arabe|arabes|maghreb|maroc|morocco|algerie|algeria|tunisie|tunisia|egypt|egypte|saudi|qatar|emirat|uae|dubai|liban|lebanon|syria|iraq|jordan|kuwait|oman|bahrain|palestine|yemen|sudan|mbc\\s*[1-5]?|mbc\\s*(action|max|drama|bollywood|masr|iraq|persia)|rotana|osn|shahid|al\\s*jazeera|alarabiya|al\\s*arabiya|nessma|el\\s*hiwar|elhiwar|watania|echorouk|ennahar|el\\s*bilad|dzair|2m\\s*maroc|al\\s*aoula|arriadia|medi1|tamazight|samira\\s*tv|bahia|iqraa|nile|dmc|cbc|art\\s*aflam|art\\s*hekayat|bein\\s*sports?\\s*ar|bein\\s*ar|ssc\\s*sport|abu\\s*dhabi\\s*sport|alkass|al\\s*kass|kass\\s*sport|dubai\\s*sport|sharjah|ksa\\s*sport)(\\b|\\]|[:|\\-/]|$)")
    private static let usUkTagRe = makeRe("(^|\\[|\\b)(us|usa|uk|gb|gbr|en|eng|english|united\\s*states|united\\s*kingdom|ca\\s*en|canada\\s*en|au|aus|sky\\s*sports?|sky\\s*cinema|sky\\s*atlantic|bt\\s*sport|tnt\\s*sports?\\s*uk|bbc\\s*(one|two|three|four|news)|itv\\s*[1-4]?|channel\\s*4|channel\\s*5|espn|fox\\s*sports?|nbc\\s*sports?|cbs\\s*sports?|abc\\s*us|hbo\\s*us|showtime\\s*us|starz\\s*us|nfl\\s*network|nba\\s*tv|nhl\\s*network|mlb\\s*network|ufc\\s*(fight\\s*pass|ppv)|ppv\\s*live|dazn\\s*(uk|us)|premier\\s*sports?)(\\b|\\]|[:|\\-/]|$)")
    private static let otherIntlTagRe = makeRe("(^|\\[|\\b)(es|esp|spain|espagne|it|ita|italy|italie|de|ger|germany|allemagne|pt|por|portugal|nl|nld|holland|tr|tur|turkey|turquie|pl|pol|poland|ru|rus|russia|ro|rou|romania|al|alb|albania|be\\s*nl|vlaam|ch\\s*de|br|bra|brazil|mx|mex|mexico|in|ind|india|pk|pak|gr|gre|greece|se|swe|no|nor|dk|den|fi|fin|latino|latam|dazn\\s*(de|it|es)|movistar|sky\\s*(de|it)|rai\\s*[1-5]|mediaset|canale\\s*5|rtl\\s*de|prosieben|sat\\.?1|zdf|ard|sport\\s*tv\\s*pt|eleven\\s*pt|ziggo|viaplay)(\\b|\\]|[:|\\-/]|$)")
    private static let frTagRe = makeRe("(^|\\b|\\[)(fr|fra|france|french|francais|tnt|be\\s*fr|ch\\s*fr|qc|canal\\s*\\+|canal\\s*plus|tf1|m6|w9|tmc|tfx|c8|cstar|cnews|bfm|gulli|rmc|cherie\\s*25|6ter|lci|ocs|cine\\s*\\+|planete|equidia|ushuaia|teletoon|infosport|automoto|l\\s*'?\\s*equipe|france\\s*[2345]|france\\s*info|france\\s*24|arte|lcp|public\\s*senat|nrj\\s*12|nrj\\s*hits|paris\\s*premiere|teva|rtl9|ab1|serie\\s*club|polar\\s*\\+|13e?me?\\s*rue|comedie\\s*\\+|canal\\s*j|tiji|piwi|mangas|game\\s*one|j-?one|m6\\s*music|trace\\s*urban|mezzo|novelas|t18|novo\\s*19|tv5\\s*monde)(\\b|\\]|$)")
    private static let frBoostRe = makeRe("(^|\\[|\\b)(fr|fra|france|french|francais|tnt|be\\s*fr|ch\\s*fr)(\\b|\\]|[:|\\-/]|$)")
    private static let prefixStripRe = makeRe("^\\s*(\\[?[a-z]{2}\\]?\\s*[:|\\-/]+\\s*)+")
    private static let qualityStripRe = makeRe("\\b(fhd|uhd|4k|8k|hd|sd|hevc|h265|h264|vip|raw|backup|low|50fps|60fps|fr|france|french|multi|vf|vostfr|live|tv\\s*live)\\b")
    private static let punctStripRe = makeRe("[|\\[\\](){}_•·]+")

    private static func detectRegionCategory(rawName: String, rawNoAcc: String, catNoAcc: String, hay: String, prio: Int) -> String? {
        if matches(arabicScriptRe, in: rawName) { return catArab }
        if matches(frPrefixRe, in: rawNoAcc) || matches(frPrefixRe, in: catNoAcc) {
            if matches(arabTagRe, in: rawNoAcc) { return catArab }
            return nil // Strictement FR
        }
        if matches(nonFrPrefixRe, in: rawNoAcc) || matches(nonFrPrefixRe, in: catNoAcc) {
            if matches(arabTagRe, in: hay) { return catArab }
            if matches(usUkTagRe, in: hay) { return catUsUk }
            return catOtherIntl
        }
        if matches(arabTagRe, in: hay) { return catArab }
        if matches(frBoostRe, in: hay) || matches(frTagRe, in: hay) { return nil }
        if matches(usUkTagRe, in: hay) { return catUsUk }
        if matches(otherIntlTagRe, in: hay) { return catOtherIntl }
        return prio < 100 ? nil : catOtherIntl
    }

    private static func matches(_ re: NSRegularExpression, in text: String) -> Bool {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return re.firstMatch(in: text, options: [], range: range) != nil
    }

    static func stripAccents(_ raw: String) -> String {
        raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
    }

    static func cleanChannelName(_ raw: String) -> String {
        var s = stripAccents(raw).lowercased()
        let r1 = NSRange(s.startIndex..<s.endIndex, in: s)
        s = prefixStripRe.stringByReplacingMatches(in: s, options: [], range: r1, withTemplate: "")
        let r2 = NSRange(s.startIndex..<s.endIndex, in: s)
        s = qualityStripRe.stringByReplacingMatches(in: s, options: [], range: r2, withTemplate: " ")
        let r3 = NSRange(s.startIndex..<s.endIndex, in: s)
        s = punctStripRe.stringByReplacingMatches(in: s, options: [], range: r3, withTemplate: " ")
        return s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static func isFrenchChannel(_ ch: TvChannelItem) -> Bool {
        let rawNoAcc = stripAccents(ch.name).lowercased()
        let catNoAcc = stripAccents(ch.category).lowercased()
        let hay = "\(rawNoAcc) \(catNoAcc) \(stripAccents(ch.genres.joined(separator: " ")).lowercased())"
        return detectRegionCategory(rawName: ch.name, rawNoAcc: rawNoAcc, catNoAcc: catNoAcc, hay: hay, prio: priorityScore(ch)) == nil
    }

    static func priorityScore(_ ch: TvChannelItem) -> Int {
        let clean = cleanChannelName(ch.name)
        let rawNoAcc = stripAccents(ch.name).lowercased()
        for (re, rank) in priorityPatterns {
            if matches(re, in: clean) || matches(re, in: rawNoAcc) {
                let qualityBonus: Int
                if rawNoAcc.contains("4k") || rawNoAcc.contains("uhd") { qualityBonus = 0 }
                else if rawNoAcc.contains("fhd") || rawNoAcc.contains("1080") { qualityBonus = 1 }
                else if rawNoAcc.contains("hd") { qualityBonus = 2 }
                else if rawNoAcc.contains("sd") || rawNoAcc.contains("low") { qualityBonus = 5 }
                else { qualityBonus = 2 }
                return rank * 10 + qualityBonus
            }
        }
        let combined = rawNoAcc + " " + stripAccents(ch.category)
        return matches(frTagRe, in: combined) ? 1000 : 5000
    }

    static func classifyGenres(_ ch: TvChannelItem) -> [String] {
        let hay = stripAccents("\(ch.name) \(ch.category) \(ch.genres.joined(separator: " "))").lowercased()
        var tags: [String] = []
        let add = { (t: String) in if !tags.contains(t) { tags.append(t) } }
        let isFr = isFrenchChannel(ch)
        if isFr && priorityScore(ch) < 900 { add(catEssentialsFr) }
        if matches(tntRe, in: hay) { add(catTnt) }
        if matches(sportRe, in: hay) { add(catSport) }
        if matches(cinemaRe, in: hay) { add(catCinema) }
        if matches(infoRe, in: hay) { add(catInfo) }
        if matches(docRe, in: hay) { add(catDocs) }
        if matches(kidsRe, in: hay) { add(catKids) }
        if matches(musicRe, in: hay) { add(catMusic) }
        if tags.isEmpty && isFr { add(catEssentialsFr) }
        return tags
    }

    static func classifySportDisciplines(_ ch: TvChannelItem) -> [String] {
        let hay = stripAccents("\(ch.name) \(ch.category) \(ch.genres.joined(separator: " "))").lowercased()
        var out: [String] = []
        let add = { (t: String) in if !out.contains(t) { out.append(t) } }
        if matches(footRe, in: hay) { add(sportFoot) }
        if matches(basketRe, in: hay) { add(sportBasket) }
        if matches(tennisRe, in: hay) { add(sportTennis) }
        if matches(autoRe, in: hay) { add(sportAuto) }
        if matches(combatRe, in: hay) { add(sportCombat) }
        if matches(rugbyRe, in: hay) { add(sportRugby) }
        if matches(otherSportRe, in: hay) { add(sportOther) }
        if out.isEmpty && matches(sportRe, in: hay) { add(sportOther) }
        return out
    }

    static func organize(_ rawChannels: [TvChannelItem]) -> TvOrganizedCatalog {
        let enriched: [(TvChannelItem, Int, Bool)] = rawChannels.map { ch in
            let rawNoAcc = stripAccents(ch.name).lowercased()
            let catNoAcc = stripAccents(ch.category).lowercased()
            let hay = "\(rawNoAcc) \(catNoAcc) \(stripAccents(ch.genres.joined(separator: " ")).lowercased())"
            let prio = priorityScore(ch)
            if let intlCat = detectRegionCategory(rawName: ch.name, rawNoAcc: rawNoAcc, catNoAcc: catNoAcc, hay: hay, prio: prio) {
                let intlItem = TvChannelItem(
                    id: ch.id, type: ch.type, name: ch.name, logo: ch.logo,
                    category: intlCat, genres: [intlCat],
                    channelNumber: ch.channelNumber, sourceBaseUrl: ch.sourceBaseUrl
                )
                return (intlItem, 9000 + prio, false)
            }

            var smartGenres: [String] = []
            let addG = { (t: String) in if !smartGenres.contains(t) { smartGenres.append(t) } }
            if prio < 900 { addG(catEssentialsFr) }
            if matches(tntRe, in: hay) { addG(catTnt) }
            let isSport = matches(sportRe, in: hay)
            if isSport { addG(catSport) }
            if matches(cinemaRe, in: hay) { addG(catCinema) }
            if matches(infoRe, in: hay) { addG(catInfo) }
            if matches(docRe, in: hay) { addG(catDocs) }
            if matches(kidsRe, in: hay) { addG(catKids) }
            if matches(musicRe, in: hay) { addG(catMusic) }
            if smartGenres.isEmpty { addG(catEssentialsFr) }

            var sportDiscs: [String] = []
            if isSport {
                let addS = { (t: String) in if !sportDiscs.contains(t) { sportDiscs.append(t) } }
                if matches(footRe, in: hay) { addS(sportFoot) }
                if matches(basketRe, in: hay) { addS(sportBasket) }
                if matches(tennisRe, in: hay) { addS(sportTennis) }
                if matches(autoRe, in: hay) { addS(sportAuto) }
                if matches(combatRe, in: hay) { addS(sportCombat) }
                if matches(rugbyRe, in: hay) { addS(sportRugby) }
                if matches(otherSportRe, in: hay) { addS(sportOther) }
                if sportDiscs.isEmpty { addS(sportOther) }
            }

            let merged = smartGenres + sportDiscs
            let primaryCat = smartGenres.first(where: { $0 != catEssentialsFr })
                ?? smartGenres.first
                ?? catEssentialsFr
            let item = TvChannelItem(
                id: ch.id, type: ch.type, name: ch.name, logo: ch.logo,
                category: primaryCat, genres: merged,
                channelNumber: ch.channelNumber, sourceBaseUrl: ch.sourceBaseUrl
            )
            return (item, prio, true)
        }

        let sorted = enriched.sorted { a, b in
            if a.2 != b.2 { return a.2 && !b.2 }
            if a.1 != b.1 { return a.1 < b.1 }
            return stripAccents(a.0.name) < stripAccents(b.0.name)
        }.enumerated().map { idx, entry in
            TvChannelItem(
                id: entry.0.id, type: entry.0.type, name: entry.0.name, logo: entry.0.logo,
                category: entry.0.category, genres: entry.0.genres,
                channelNumber: idx + 1, sourceBaseUrl: entry.0.sourceBaseUrl
            )
        }

        let mainOrder = [catEssentialsFr, catTnt, catSport, catCinema, catInfo, catDocs, catKids, catMusic]
        let orderedMainCats = mainOrder.filter { cat in
            sorted.contains { $0.category == cat || $0.genres.contains(cat) }
        }
        let intlOrder = [catArab, catUsUk, catOtherIntl].filter { cat in
            sorted.contains { $0.category == cat || $0.genres.contains(cat) }
        }
        let activeDisciplines = allSportDisciplines.filter { disc in
            disc == sportAll || sorted.contains { $0.genres.contains(disc) }
        }
        return TvOrganizedCatalog(
            channels: sorted,
            categories: orderedMainCats + intlOrder,
            sportDisciplines: activeDisciplines
        )
    }

    static func matchesSearch(_ ch: TvChannelItem, rawQuery: String) -> Bool {
        let q = stripAccents(rawQuery).lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return true }
        let hay = stripAccents("\(ch.channelNumber) \(ch.name) \(cleanChannelName(ch.name)) \(ch.category) \(ch.genres.joined(separator: " "))").lowercased()
        let tokens = q.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        if tokens.allSatisfy({ hay.contains($0) }) { return true }

        let aliasCat: String?
        switch q {
        case "foot", "football", "ligue 1", "ligue1", "soccer", "champions": aliasCat = sportFoot
        case "basket", "nba": aliasCat = sportBasket
        case "tennis", "roland": aliasCat = sportTennis
        case "f1", "formule 1", "moto", "motogp", "auto": aliasCat = sportAuto
        case "ufc", "mma", "boxe", "combat", "catch": aliasCat = sportCombat
        case "rugby", "top 14", "top14": aliasCat = sportRugby
        case "golf", "cyclisme", "velo", "tour de france", "cheval": aliasCat = sportOther
        case "sport", "sports": aliasCat = catSport
        case "tnt": aliasCat = catTnt
        case "film", "films", "cine", "cinema": aliasCat = catCinema
        case "info", "news", "actu", "actualite": aliasCat = catInfo
        case "doc", "docu", "documentaire": aliasCat = catDocs
        case "enfant", "jeunesse", "kids", "anime", "dessin": aliasCat = catKids
        case "musique", "music": aliasCat = catMusic
        default: aliasCat = nil
        }
        guard let aliasCat else { return false }
        return ch.category == aliasCat || ch.genres.contains(aliasCat)
    }
}

final class TvEpgService {
    static let shared = TvEpgService()
    private init() {}

    private let tntUrl = URL(string: "https://xmltvfr.fr/xmltv/xmltv_tnt.xml")!
    private let fullUrl = URL(string: "https://xmltvfr.fr/xmltv/xmltv_fr.xml")!
    private let cacheTTL: TimeInterval = 25 * 60

    private let lock = NSLock()
    private var cachedAt: TimeInterval = 0
    private var fullLoaded = false
    private var cachedChannels: [String: TvChannelEpg] = [:]
    private var cachedLogos: [String: String] = [:]

    static func normalizeKey(_ raw: String) -> String {
        var s = TvCatalogOrganizer.cleanChannelName(raw)
        s = s.replacingOccurrences(of: "+", with: "plus")
        s = s.replacingOccurrences(of: "&", with: "et")
        s = s.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(String.init).joined()
        switch s {
        case "fr2", "france2tv": return "france2"
        case "fr3", "france3tv": return "france3"
        case "fr4", "france4tv": return "france4"
        case "fr5", "france5tv": return "france5"
        case "cplus", "canal": return "canalplus"
        case "lachainelequipe", "lequipe21", "equipe", "equipe21": return "lequipe"
        case "bfm": return "bfmtv"
        case "nt1": return "tfx"
        case "tf1seriesfilms", "tf1seriesetfilms": return "tf1seriesfilms"
        case "lachaineparlementaire", "lcppublicsenat": return "lcp"
        default:
            if s.hasPrefix("beinsport") && !s.hasPrefix("beinsports") {
                return "beinsports" + s.dropFirst("beinsport".count)
            }
            return s
        }
    }

    func findEpg(for channelName: String, in map: [String: TvChannelEpg]? = nil) -> TvChannelEpg? {
        let source: [String: TvChannelEpg]
        if let m = map {
            source = m
        } else {
            lock.lock(); source = cachedChannels; lock.unlock()
        }
        guard !source.isEmpty else { return nil }
        let key = Self.normalizeKey(channelName)
        guard !key.isEmpty else { return nil }
        if let exact = source[key] { return exact }
        for (k, v) in source where k.count >= 3 {
            if (key.hasPrefix(k) && key.count - k.count <= 4) || (k.hasPrefix(key) && k.count - key.count <= 4) {
                return v
            }
        }
        for (k, v) in source where k.count >= 5 {
            if key.contains(k) || k.contains(key) { return v }
        }
        return nil
    }

    private static let ptvBase = "https://www.programme-tv.net/imgre/fit/~2~channel~"
    private static let officialFrBadges: [String: (String, UInt32)] = [
        "tf1": ("\(ptvBase)f2b6de26acc4dc3e.png/480x480/quality/100/tf1.png", 0x1D4ED8),
        "france2": ("\(ptvBase)606394a5b095653a.png/480x480/quality/100/france-2.png", 0xE11D48),
        "france3": ("\(ptvBase)61eebbb6e38360ae.png/480x480/quality/100/france-3.png", 0x0284C7),
        "canalplus": ("\(ptvBase)897223a57e2e8ae5.png/480x480/quality/100/canal.png", 0x111827),
        "france5": ("\(ptvBase)5f611b705ca3f017.png/480x480/quality/100/france-5.png", 0x16A34A),
        "m6": ("\(ptvBase)46c2dbade9ac9fed.png/480x480/quality/100/m6.png", 0x1E3A8A),
        "arte": ("\(ptvBase)d6bb7624abff43ac.png/480x480/quality/100/arte.png", 0xEA580C),
        "w9": ("\(ptvBase)15acfc705e2d4dd8.png/480x480/quality/100/w9.png", 0x7C3AED),
        "tmc": ("\(ptvBase)b2c9618d914140d0.png/480x480/quality/100/tmc.png", 0x2563EB),
        "tfx": ("\(ptvBase)71e551462d6114e5.png/480x480/quality/100/tfx.png", 0xE11D48),
        "lcp": ("\(ptvBase)080eb27517dd16c6.png/480x480/quality/100/la-chaine-parlementaire.png", 0x1D4ED8),
        "france4": ("\(ptvBase)e02946cfb82e5310.png/480x480/quality/100/france-4.png", 0x7C3AED),
        "bfmtv": ("\(ptvBase)9048e02338fb1134.png/480x480/quality/100/bfmtv.png", 0x1D4ED8),
        "cnews": ("\(ptvBase)952ec4ae63b20c1b.png/480x480/quality/100/cnews.png", 0xDC2626),
        "cstar": ("\(ptvBase)9583d8a6fa9d6ade.png/480x480/quality/100/cstar.png", 0x111827),
        "gulli": ("\(ptvBase)059a8175b83117fd.png/480x480/quality/100/gulli.png", 0x16A34A),
        "t18": ("\(ptvBase)3deccc95e7e75463.png/480x480/quality/100/t18.png", 0x2563EB),
        "novo19": ("\(ptvBase)113b817bb2e5c3a6.png/480x480/quality/100/novo19.png", 0x0284C7),
        "tf1seriesfilms": ("\(ptvBase)3104ccb3015a8669.png/480x480/quality/100/tf1-series-films.png", 0x1D4ED8),
        "lequipe": ("\(ptvBase)060edf53b072af43.png/480x480/quality/100/l-equipe.png", 0xDC2626),
        "6ter": ("\(ptvBase)ceee54072118570a.png/480x480/quality/100/6ter.png", 0x16A34A),
        "rmcstory": ("\(ptvBase)56b83775344955b8.png/480x480/quality/100/rmc-story.png", 0xDC2626),
        "rmcdecouverte": ("\(ptvBase)a95c9fa646201300.png/480x480/quality/100/rmc-decouverte.png", 0x0EA5E9),
        "rmclife": ("\(ptvBase)91bf2b7762746d0c.png/480x480/quality/100/rmc-life.png", 0xE11D48),
        "cherie25": ("\(ptvBase)91bf2b7762746d0c.png/480x480/quality/100/rmc-life.png", 0xE11D48),
        "lci": ("\(ptvBase)1314d39cfeea2a5c.png/480x480/quality/100/lci-la-chaine-info.png", 0x1D4ED8),
        "franceinfo": ("\(ptvBase)367eff2d23ab1357.png/480x480/quality/100/franceinfo.png", 0xEAB308),
        "canalplusgrandecran": ("\(ptvBase)6826f74c606125a6.png/480x480/quality/100/canal-grand-ecran.png", 0x111827),
        "canalplusboxoffice": ("\(ptvBase)69a3e9057bb45421.png/480x480/quality/100/canal-box-office.png", 0x111827),
        "canalpluscinema": ("\(ptvBase)0b078790aeb2d121.png/480x480/quality/100/canal-cinema.png", 0xDC2626),
        "canalpluscinemas": ("\(ptvBase)0b078790aeb2d121.png/480x480/quality/100/canal-cinema.png", 0xDC2626),
        "canalplusdocs": ("\(ptvBase)b0dab3f2632272a9.png/480x480/quality/100/canal-docs.png", 0x0284C7),
        "canalpluskids": ("\(ptvBase)a0c591e8c97c5f9d.png/480x480/quality/100/canal-kids.png", 0xF59E0B),
        "canalplusfoot": ("\(ptvBase)335ee2c06aacae64.png/480x480/quality/100/canal-foot.png", 0x16A34A),
        "canalplussport": ("\(ptvBase)2b97b0fb1264c28d.png/480x480/quality/100/canal-sport.png", 0xEAB308),
        "canalplussport360": ("\(ptvBase)c883cdc8949cc276.png/480x480/quality/100/canal-sport-360.png", 0xEAB308),
        "canalpluspremierleague": ("\(ptvBase)6f1b7ba211ef9b56.png/480x480/quality/100/canal-premier-league.png", 0x7C3AED),
        "beinsports1": ("\(ptvBase)8884f09c3361af44.png/480x480/quality/100/bein-sports-1.png", 0x6D28D9),
        "beinsports2": ("\(ptvBase)2fa633f39d6c3033.png/480x480/quality/100/bein-sports-2.png", 0x6D28D9),
        "beinsports3": ("\(ptvBase)d5aee128665b32a9.png/480x480/quality/100/bein-sports-3.png", 0x6D28D9),
        "beinsportsmax4": ("\(ptvBase)f477968320ad7f2d.png/480x480/quality/100/bein-sports-max-4.png", 0x6D28D9),
        "beinsportsmax5": ("\(ptvBase)c4ea43a2003fd8f8.png/480x480/quality/100/bein-sports-max-5.png", 0x6D28D9),
        "beinsportsmax6": ("\(ptvBase)1c56a2b0848f53c9.png/480x480/quality/100/bein-sports-max-6.png", 0x6D28D9),
        "beinsportsmax7": ("\(ptvBase)3f6b355dbbc53d15.png/480x480/quality/100/bein-sports-max-7.png", 0x6D28D9),
        "beinsportsmax8": ("\(ptvBase)d158ab4de3140d50.png/480x480/quality/100/bein-sports-max-8.png", 0x6D28D9),
        "beinsportsmax9": ("\(ptvBase)3149edbf3b3b1738.png/480x480/quality/100/bein-sports-max-9.png", 0x6D28D9),
        "beinsportsmax10": ("\(ptvBase)57cc7cfcf4f15450.png/480x480/quality/100/bein-sports-max-10.png", 0x6D28D9),
        "eurosport1": ("\(ptvBase)277882f801bd3f7b.png/480x480/quality/100/eurosport-1.png", 0x1D4ED8),
        "eurosport2": ("\(ptvBase)196acf0142c66a68.png/480x480/quality/100/eurosport-2.png", 0x1D4ED8),
        "rmcsport1": ("\(ptvBase)e08d0f4124b46a3e.png/480x480/quality/100/rmc-sport-1.png", 0xDC2626),
        "rmcsport2": ("\(ptvBase)7123b0e700cbccac.png/480x480/quality/100/rmc-sport-2.png", 0xDC2626),
        "infosportplus": ("\(ptvBase)fa910210e6776e9a.png/480x480/quality/100/infosport.png", 0xDC2626),
        "golfplus": ("\(ptvBase)222f4c51ddee1398.png/480x480/quality/100/golf.png", 0x16A34A),
        "automoto": ("\(ptvBase)af9996c05345acc0.png/480x480/quality/100/automoto.png", 0xDC2626),
        "equidia": ("\(ptvBase)cef3a55acddd13b3.png/480x480/quality/100/equidia.png", 0x16A34A),
        "ocs": ("\(ptvBase)7246bab97d61b8e2.png/480x480/quality/100/cine-premier.png", 0xEA580C),
        "cinepluspremier": ("\(ptvBase)7246bab97d61b8e2.png/480x480/quality/100/cine-premier.png", 0xEA580C),
        "cineplusfrisson": ("\(ptvBase)75b212bb20dd0d9f.png/480x480/quality/100/cine-frisson.png", 0xDC2626),
        "cineplusemotion": ("\(ptvBase)a4315e8ee099e046.png/480x480/quality/100/cine-emotion.png", 0xEC4899),
        "cineplusfamily": ("\(ptvBase)aa3a208e4af5aa5c.png/480x480/quality/100/cine-famiz.png", 0xF59E0B),
        "cineplusfamiz": ("\(ptvBase)aa3a208e4af5aa5c.png/480x480/quality/100/cine-famiz.png", 0xF59E0B),
        "cineplusclassic": ("\(ptvBase)2d69cbbd735c68d3.png/480x480/quality/100/cine-classic.png", 0x6B7280),
        "cineplusfestival": ("\(ptvBase)1bda9959c4080bd1.png/480x480/quality/100/cine-club.png", 0x7C3AED),
        "parispremiere": ("\(ptvBase)ecf598fd002ccb9a.png/480x480/quality/100/paris-premiere.png", 0xEAB308),
        "teva": ("\(ptvBase)4421904d874fa072.png/480x480/quality/100/teva.png", 0xEC4899),
        "rtl9": ("\(ptvBase)39e76725dfcc33a3.png/480x480/quality/100/rtl-9.png", 0xDC2626),
        "ab1": ("\(ptvBase)a15b4a2cb74dfd54.png/480x480/quality/100/ab-1.png", 0xEA580C),
        "serieclub": ("\(ptvBase)a341f0fb3b68e0be.png/480x480/quality/100/serieclub.png", 0x7C3AED),
        "polarplus": ("\(ptvBase)138de7b2386a5c10.png/480x480/quality/100/polar.png", 0x111827),
        "tvbreizh": ("\(ptvBase)eda4c23255b4fed2.png/480x480/quality/100/tvbreizh.png", 0x111827),
        "tcmcinema": ("\(ptvBase)1380c434ba314175.png/480x480/quality/100/tcm-cinema.png", 0xDC2626),
        "warnertv": ("\(ptvBase)6d75450123e766d6.png/480x480/quality/100/warner-tv.png", 0x1D4ED8),
        "13emerue": ("\(ptvBase)c7a8275787244ffe.png/480x480/quality/100/13eme-rue.png", 0xDC2626),
        "comedieplus": ("\(ptvBase)b419616020702bc2.png/480x480/quality/100/comedie.png", 0xF59E0B),
        "comedycentral": ("\(ptvBase)9c61401af35f66ed.png/480x480/quality/100/comedy-central.png", 0x111827),
        "novelas": ("\(ptvBase)f3163a740d07c24f.png/480x480/quality/100/novelas-tv.png", 0xEC4899),
        "discoverychannel": ("\(ptvBase)14a98ca33c9c2ff1.png/480x480/quality/100/discovery-channel.png", 0x0284C7),
        "nationalgeographic": ("\(ptvBase)c00912008deb7144.png/480x480/quality/100/national-geographic.png", 0xEAB308),
        "natgeowild": ("\(ptvBase)14a37deb1ba9efc4.png/480x480/quality/100/nat-geo-wild.png", 0xEAB308),
        "planeteplus": ("\(ptvBase)475677d45988adc5.png/480x480/quality/100/planete.png", 0x0284C7),
        "ushuaiatv": ("\(ptvBase)778073cbbd827d7a.png/480x480/quality/100/ushuaia-tv.png", 0x16A34A),
        "histoire": ("\(ptvBase)354060da3ea6eca2.png/480x480/quality/100/histoire-tv.png", 0xB45309),
        "toutelhistoire": ("\(ptvBase)37b4a846e6d5f66d.png/480x480/quality/100/toute-l-histoire.png", 0xB45309),
        "animaux": ("\(ptvBase)d5bfad7c376468c6.png/480x480/quality/100/animaux.png", 0x16A34A),
        "scienceetvietv": ("\(ptvBase)b6e7fa007605d89d.png/480x480/quality/100/science-vie-tv.png", 0xDC2626),
        "chasseetpeche": ("\(ptvBase)1da0d9af361d68eb.png/480x480/quality/100/chasse-et-peche.png", 0x15803D),
        "trek": ("\(ptvBase)12312ff19aafd42a.png/480x480/quality/100/trek.png", 0x16A34A),
        "crimedistrict": ("\(ptvBase)1bcbad6f4e80e540.png/480x480/quality/100/crime-district.png", 0xDC2626),
        "disneychannel": ("\(ptvBase)ab11120cc94674c8.png/480x480/quality/100/disney-channel.png", 0x2563EB),
        "disneyjunior": ("\(ptvBase)a8f41a637b5bb2b8.png/480x480/quality/100/disney-junior.png", 0xEC4899),
        "cartoonnetwork": ("\(ptvBase)98316e754a46584c.png/480x480/quality/100/cartoon-network.png", 0x111827),
        "boomerang": ("\(ptvBase)2d1423f31cdcab25.png/480x480/quality/100/boomerang.png", 0x0284C7),
        "canalj": ("\(ptvBase)af78921dcd4437f4.png/480x480/quality/100/canal-j.png", 0xF59E0B),
        "tiji": ("\(ptvBase)bca7f0d3d25813cd.png/480x480/quality/100/tiji.png", 0xEC4899),
        "piwiplus": ("\(ptvBase)c35f8535cf204eb6.png/480x480/quality/100/piwi.png", 0xF59E0B),
        "teletoonplus": ("\(ptvBase)4812394f3595c85a.png/480x480/quality/100/teletoon.png", 0x0284C7),
        "nickelodeon": ("\(ptvBase)96073033160e9e0f.png/480x480/quality/100/nickelodeon.png", 0xEA580C),
        "nickelodeonjunior": ("\(ptvBase)4978e09688e54ba3.png/480x480/quality/100/nickelodeon-junior.png", 0x0284C7),
        "mangas": ("\(ptvBase)a624ee4f7be827c4.png/480x480/quality/100/mangas.png", 0xEA580C),
        "euronews": ("\(ptvBase)648eb1fd8a151da0.png/480x480/quality/100/euronews.png", 0x1D4ED8),
        "france24": ("\(ptvBase)afbbeba076c073d9.png/480x480/quality/100/france-24.png", 0x0284C7),
        "bfmbusiness": ("\(ptvBase)7eb91da112d351e5.png/480x480/quality/100/bfm-business.png", 0x1D4ED8),
        "tv5monde": ("\(ptvBase)0231873fab336015.png/480x480/quality/100/tv5monde.png", 0x0284C7),
        "nrjhits": ("\(ptvBase)5fcf445d3654fc44.png/480x480/quality/100/nrj-hits.png", 0xDC2626),
        "m6music": ("\(ptvBase)b4eb6aa19b3ef5f1.png/480x480/quality/100/m6-music.png", 0x7C3AED),
        "mezzo": ("\(ptvBase)f9c76c49decc08ac.png/480x480/quality/100/mezzo.png", 0xDC2626),
        "rfmtv": ("\(ptvBase)c4e3c171a764c4e1.png/480x480/quality/100/rfm-tv.png", 0x1D4ED8),
        "melodytv": ("\(ptvBase)627c155dadd4f6ca.png/480x480/quality/100/melody.png", 0xEA580C),
        "mcm": ("\(ptvBase)9f3991bdc4b3b017.png/480x480/quality/100/mcm.png", 0xDC2626)
    ]

    func findOfficialBadge(for channelName: String) -> TvOqeeBadgeInfo? {
        let key = Self.normalizeKey(channelName)
        guard !key.isEmpty else { return nil }
        let hit: (String, UInt32)? = {
            if let exact = Self.officialFrBadges[key] { return exact }
            if key.hasPrefix("france3") { return Self.officialFrBadges["france3"] }
            if key.hasPrefix("bfm") { return Self.officialFrBadges["bfmtv"] }
            if key.hasPrefix("beinsportsmax") { return Self.officialFrBadges["beinsportsmax4"] }
            if key.hasPrefix("beinsports") { return Self.officialFrBadges["beinsports1"] }
            if key.hasPrefix("rmcsport") { return Self.officialFrBadges["rmcsport1"] }
            if key.hasPrefix("canalplus") { return Self.officialFrBadges["canalplus"] }
            if key.hasPrefix("tf1") && !key.contains("series") { return Self.officialFrBadges["tf1"] }
            return Self.officialFrBadges.first(where: { $0.key.count >= 4 && key.hasPrefix($0.key) })?.value
        }()
        return hit.map { TvOqeeBadgeInfo(logoUrl: $0.0, isLightBg: true, ringColorHex: $0.1) }
    }

    func findXmltvLogo(for channelName: String) -> String? {
        let logos: [String: String]
        lock.lock(); logos = cachedLogos; lock.unlock()
        guard !logos.isEmpty else { return nil }
        let key = Self.normalizeKey(channelName)
        guard !key.isEmpty else { return nil }
        if let exact = logos[key] { return exact }
        for (k, v) in logos where k.count >= 3 {
            if (key.hasPrefix(k) && key.count - k.count <= 3) || (k.hasPrefix(key) && k.count - key.count <= 3) {
                return v
            }
        }
        return nil
    }

    func resolveOqeeBadge(for ch: TvChannelItem?) -> TvOqeeBadgeInfo {
        guard let ch else { return TvOqeeBadgeInfo(logoUrl: nil, isLightBg: true, ringColorHex: 0xD1D5DB) }
        if let off = findOfficialBadge(for: ch.name) { return off }
        if let xml = findXmltvLogo(for: ch.name) { return TvOqeeBadgeInfo(logoUrl: xml, isLightBg: true, ringColorHex: 0xD1D5DB) }
        if let own = ch.logo?.trimmingCharacters(in: .whitespacesAndNewlines), !own.isEmpty {
            return TvOqeeBadgeInfo(logoUrl: own, isLightBg: false, ringColorHex: 0xD1D5DB)
        }
        return TvOqeeBadgeInfo(logoUrl: nil, isLightBg: true, ringColorHex: 0xD1D5DB)
    }

    func findBestLogo(for channelName: String) -> String? {
        if let off = findOfficialBadge(for: channelName)?.logoUrl { return off }
        return findXmltvLogo(for: channelName)
    }

    func loadEpg(includeFullCatalog: Bool = true) async -> [String: TvChannelEpg] {
        let now = Date().timeIntervalSince1970
        lock.lock()
        let fresh = !cachedChannels.isEmpty && (now - cachedAt) < cacheTTL && (!includeFullCatalog || fullLoaded)
        let snapshot = cachedChannels
        lock.unlock()
        if fresh {
            return Self.refreshTimePointers(snapshot, now: now)
        }

        let targetUrl = includeFullCatalog ? fullUrl : tntUrl
        let parsed = await fetchAndParse(url: targetUrl, now: now)
        if !parsed.0.isEmpty {
            lock.lock()
            for (k, v) in parsed.0 { cachedChannels[k] = v }
            for (k, v) in parsed.1 { cachedLogos[k] = v }
            cachedAt = now
            if includeFullCatalog { fullLoaded = true }
            let out = cachedChannels
            lock.unlock()
            return Self.refreshTimePointers(out, now: Date().timeIntervalSince1970)
        }
        if includeFullCatalog {
            let fallback = await fetchAndParse(url: tntUrl, now: now)
            if !fallback.0.isEmpty {
                lock.lock()
                for (k, v) in fallback.0 { cachedChannels[k] = v }
                for (k, v) in fallback.1 { cachedLogos[k] = v }
                cachedAt = now
                let out = cachedChannels
                lock.unlock()
                return Self.refreshTimePointers(out, now: Date().timeIntervalSince1970)
            }
        }
        lock.lock(); let cur = cachedChannels; lock.unlock()
        return Self.refreshTimePointers(cur, now: Date().timeIntervalSince1970)
    }

    static func refreshTimePointers(_ source: [String: TvChannelEpg], now: TimeInterval = Date().timeIntervalSince1970) -> [String: TvChannelEpg] {
        guard !source.isEmpty else { return [:] }
        var out: [String: TvChannelEpg] = [:]
        out.reserveCapacity(source.count)
        for (k, entry) in source {
            let progs = entry.schedule
            let curIdx = progs.firstIndex { now >= $0.startTime && now < $0.stopTime }
            let current = curIdx.map { progs[$0] }
            let previous: TvEpgProgram?
            if let idx = curIdx, idx > 0 { previous = progs[idx - 1] }
            else { previous = progs.last { $0.stopTime <= now } }
            let next: TvEpgProgram?
            if let idx = curIdx, idx + 1 < progs.count { next = progs[idx + 1] }
            else { next = progs.first { $0.startTime >= now } }
            out[k] = TvChannelEpg(
                channelName: entry.channelName,
                iconUrl: entry.iconUrl,
                previous: previous,
                current: current,
                next: next,
                schedule: progs
            )
        }
        return out
    }

    private func fetchAndParse(url: URL, now: TimeInterval) async -> ([String: TvChannelEpg], [String: String]) {
        var req = URLRequest(url: url, timeoutInterval: 20)
        req.setValue("gzip, deflate", forHTTPHeaderField: "Accept-Encoding")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              !data.isEmpty else {
            return ([:], [:])
        }
        return await Task.detached(priority: .utility) {
            let delegate = XmltvStreamParser(now: now)
            let parser = XMLParser(data: data)
            parser.delegate = delegate
            parser.parse()
            return delegate.buildResult()
        }.value
    }
}

private final class XmltvStreamParser: NSObject, XMLParserDelegate {
    private let now: TimeInterval
    private let windowStart: TimeInterval
    private let windowEnd: TimeInterval

    private var idToNames: [String: [String]] = [:]
    private var idToDisplay: [String: String] = [:]
    private var idToIcon: [String: String] = [:]
    private var idToPrograms: [String: [TvEpgProgram]] = [:]

    private var currentElement = ""
    private var inChannelId: String? = nil
    private var inProgChannelId: String? = nil
    private var keepProg = false
    private var progStart: TimeInterval = 0
    private var progStop: TimeInterval = 0
    private var progTitle = ""
    private var progSubTitle = ""
    private var progDesc = ""
    private var progCat = ""
    private var progIconUrl: String? = nil
    private var textBuffer = ""

    private let fmtWithZone: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMddHHmmss Z"
        return f
    }()
    private let fmtLocal: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "Europe/Paris")
        f.dateFormat = "yyyyMMddHHmmss"
        return f
    }()

    init(now: TimeInterval) {
        self.now = now
        self.windowStart = now - 4 * 3600
        self.windowEnd = now + 14 * 3600
    }

    private func parseTime(_ raw: String?) -> TimeInterval {
        guard let raw else { return 0 }
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count >= 19, let d = fmtWithZone.date(from: String(t.prefix(20))) {
            return d.timeIntervalSince1970
        }
        if t.count >= 14, let d = fmtLocal.date(from: String(t.prefix(14))) {
            return d.timeIntervalSince1970
        }
        return 0
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        currentElement = elementName
        textBuffer = ""
        switch elementName {
        case "channel":
            inChannelId = attributeDict["id"]
        case "icon":
            if let src = attributeDict["src"]?.trimmingCharacters(in: .whitespacesAndNewlines), !src.isEmpty {
                if let cid = inChannelId, idToIcon[cid] == nil {
                    idToIcon[cid] = src
                } else if keepProg, progIconUrl == nil {
                    progIconUrl = src
                }
            }
        case "programme":
            let cid = attributeDict["channel"]
            let s = parseTime(attributeDict["start"])
            let e = parseTime(attributeDict["stop"])
            if let cid, s > 0, e > s, e >= windowStart, s <= windowEnd {
                inProgChannelId = cid
                progStart = s
                progStop = e
                progTitle = ""
                progSubTitle = ""
                progDesc = ""
                progCat = ""
                progIconUrl = nil
                keepProg = true
            } else {
                inProgChannelId = nil
                keepProg = false
            }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if (inChannelId != nil && currentElement == "display-name")
            || (keepProg && (currentElement == "title" || currentElement == "sub-title" || currentElement == "desc" || currentElement == "category")) {
            textBuffer += string
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let trimmed = textBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
        switch elementName {
        case "display-name":
            if let cid = inChannelId, !trimmed.isEmpty {
                idToNames[cid, default: []].append(trimmed)
                if idToDisplay[cid] == nil { idToDisplay[cid] = trimmed }
            }
        case "channel":
            inChannelId = nil
        case "title":
            if keepProg && progTitle.isEmpty { progTitle = trimmed }
        case "sub-title":
            if keepProg && progSubTitle.isEmpty { progSubTitle = String(trimmed.prefix(120)) }
        case "desc":
            if keepProg && progDesc.isEmpty { progDesc = String(trimmed.prefix(280)) }
        case "category":
            if keepProg && progCat.isEmpty { progCat = trimmed }
        case "programme":
            if keepProg, let cid = inProgChannelId, !progTitle.isEmpty {
                idToPrograms[cid, default: []].append(
                    TvEpgProgram(title: progTitle, subTitle: progSubTitle, description: progDesc, category: progCat, iconUrl: progIconUrl, startTime: progStart, stopTime: progStop)
                )
            }
            keepProg = false
            inProgChannelId = nil
        default:
            break
        }
        textBuffer = ""
        currentElement = ""
    }

    func buildResult() -> ([String: TvChannelEpg], [String: String]) {
        var epgMap: [String: TvChannelEpg] = [:]
        var logoMap: [String: String] = [:]
        for (cid, names) in idToNames {
            let progs = (idToPrograms[cid] ?? []).sorted { $0.startTime < $1.startTime }
            let disp = idToDisplay[cid] ?? names.first ?? cid
            let icon = idToIcon[cid]
            let entry = TvChannelEpg(channelName: disp, iconUrl: icon, previous: nil, current: nil, next: nil, schedule: progs)
            var keys = Set<String>()
            for n in names {
                let nk = TvEpgService.normalizeKey(n)
                if !nk.isEmpty { keys.insert(nk) }
            }
            let idPart = cid.components(separatedBy: ".").first ?? cid
            let idk = TvEpgService.normalizeKey(idPart)
            if !idk.isEmpty { keys.insert(idk) }

            for k in keys {
                if let icon, logoMap[k] == nil { logoMap[k] = icon }
                if !progs.isEmpty && epgMap[k] == nil { epgMap[k] = entry }
            }
        }
        return (TvEpgService.refreshTimePointers(epgMap, now: now), logoMap)
    }
}
