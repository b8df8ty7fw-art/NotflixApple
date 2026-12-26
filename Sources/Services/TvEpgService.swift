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

    func findBestLogo(for channelName: String) -> String? {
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
