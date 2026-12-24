import Foundation

/// The hours of last night in the member's own words, found on the phone: "I slept from 5 to 9:30", "couché à 5 h, levé à 9 h 30". Orbi
/// puts them into the check-in himself (`OrbiNight`); this hears what did not get there: an older server, or words he could not place.
/// Strict on purpose: a sentence it is not sure of gives nothing. French and English; "from … to …" in German and Italian too.
enum SpokenNight {
    struct Hours: Equatable, Sendable {
        var bed: Int?
        var wake: Int?
    }

    /// Shorter than this is a nap, longer is a misunderstanding.
    static let least = 150
    static let most = 14 * 60

    /// `now`, in minutes after midnight: nobody has got up later than that. The last sentence that tells it wins.
    static func hours(in words: String, now: Int? = nil) -> Hours? {
        sentences(words).reversed().lazy.compactMap { read($0, now: now) }.first
    }

    // MARK: Words

    private static let slept = #"(?:slept|asleep|dormi|geschlafen|dormito|in bed|au lit)"#
    private static let from = #"(?:from|between|de|d'|entre|von|zwischen|dalle|dall'|tra)"#
    private static let to = #"(?:to|till|til|until|and|a|jusqu'a|et|bis|und|alle|all'|e)"#
    private static let at = #"(?:at|around|about|by|since|a|vers|depuis)"#
    private static let inBed = #"(?:to bed|fell asleep|in bed|couche(?:e|es|s)?|endormie?s?|au lit)"#
    private static let up = #"(?:got up|get up|been up|levee?s?|debout)"#
    private static let woke = #"(?:woke(?: up)?|reveillee?s?)"#
    private static let awake = #"\b(?:awake|woke(?: up)?|up|reveillee?s?|eveillee?s?|insomni\w*)"#
    /// Hour, minutes, am or pm; or midnight.
    private static let time = #"(?:(midnight|minuit|mitternacht|mezzanotte)|(\d{1,2})(?!\d)(?:(?:\s?(?::|h|heures?|uhr)\s?|\.|\s)(\d{2})(?!\d)|\s?(?:h|heures?|uhr|o'clock)\b)?(?:\s?([ap])\.?m\b\.?)?)(?!\s?(?:hours?|minutes?|min|mins|stunden)\b)"#
    /// Another day, a habit, a wish or a nap.
    private static let other = #"\b(?:usual|usually|normally|every|always|tomorrow|tonight|should|would|want|will|nap|siesta|afternoon|habitude|habituellement|normalement|toujours|demain|ce soir|devrais|voudrais|aimerais|vais|sieste|apres-midi|morgen abend|normalerweise|nickerchen|di solito|domani|pisolino)\b|\byesterday\b(?! (?:evening|night))|\bhier\b(?! soir)"#

    private static let numbers: [String: String] = [
        "one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10", "eleven": "11", "twelve": "12",
        "une": "1", "deux": "2", "trois": "3", "quatre": "4", "cinq": "5", "sept": "7", "huit": "8", "neuf": "9", "dix": "10", "onze": "11",
        "fifteen": "15", "thirty": "30", "quinze": "15", "trente": "30",
    ]

    private static func sentences(_ words: String) -> [String] {
        let plain = CoachGuard.normalise(words.replacingOccurrences(of: "\n", with: ". "))
        return plain.replacingOccurrences(of: #"[.?!;]\s"#, with: "\n", options: .regularExpression).split(separator: "\n").map(String.init)
    }

    private static func digits(_ sentence: String) -> String {
        var text = sentence.split(separator: " ").map { word -> String in
            let bare = word.trimmingCharacters(in: CharacterSet(charactersIn: ","))
            return numbers[bare].map { $0 + (word.hasSuffix(",") ? "," : "") } ?? String(word)
        }.joined(separator: " ")
        text = text.replacingOccurrences(of: #"half past (\d{1,2})"#, with: "$1:30", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(\d{1,2})\s?(?:h|heures?) et demie?"#, with: "$1:30", options: .regularExpression)
        return text.replacingOccurrences(of: #"(\d{1,2})\s?(?:h|heures?) et quart"#, with: "$1:15", options: .regularExpression)
    }

    // MARK: Reading

    private static func read(_ sentence: String, now: Int?) -> Hours? {
        guard sentence.range(of: #"\b(?:\#(slept)|\#(inBed)|\#(up))\b"#, options: .regularExpression) != nil,
              sentence.range(of: other, options: .regularExpression) == nil else { return nil }
        let text = digits(sentence)
        // "I slept badly, awake from 2 to 5" is the hole in a night, not the night.
        if text.range(of: awake + #"\b.{0,12}?\b"# + from + #"\s?\d"#, options: .regularExpression) != nil { return nil }
        let range = #"\b\#(from)\s?\#(time)\s\#(to)\s?\#(time)"#
        if let found = groups(#"\b\#(slept)\b.{0,40}?"# + range, in: text) ?? groups(range + #".{0,30}?\b\#(slept)\b"#, in: text) {
            return night(clock(found, 0), clock(found, 4), now: now)
        }
        let bed = groups(#"\b\#(inBed)\b.{0,16}?\b\#(at)\s\#(time)"#, in: text).map { clock($0, 0) } ?? []
        let rise = groups(#"\b\#(up)\b.{0,16}?\b\#(at)\s\#(time)"#, in: text).map { clock($0, 0) } ?? []
        // Waking is not getting up: alone, or in the small hours, it is a night that went on.
        let waking = groups(#"\b\#(woke)\b.{0,16}?\b\#(at)\s\#(time)"#, in: text).map { clock($0, 0) } ?? []
        if !bed.isEmpty, let whole = night(bed, rise.isEmpty ? waking.filter { $0 >= 5 * 60 } : rise, now: now) { return whole }
        if let first = rise.first { return now.map { first <= $0 + 15 } ?? true ? Hours(bed: nil, wake: first) : nil }
        // Said in the evening, a bed is tonight's.
        if bed.isEmpty || now.map({ $0 >= 18 * 60 }) ?? false { return nil }
        // Alone, a bed time is in the evening or the small hours.
        return Hours(bed: bed.first { $0 >= 18 * 60 || $0 < 6 * 60 } ?? bed[0], wake: nil)
    }

    /// The pair that makes a night: "from 11 to 7" begins at 23:00.
    private static func night(_ beds: [Int], _ wakes: [Int], now: Int?) -> Hours? {
        for wake in wakes where now.map({ wake <= $0 + 15 }) ?? true {
            for bed in beds where (least...most).contains(DialClock.span(from: bed, to: wake)) { return Hours(bed: bed, wake: wake) }
        }
        return nil
    }

    /// The minutes a spoken time can mean, the morning first.
    private static func clock(_ found: [String?], _ first: Int) -> [Int] {
        if found[first] != nil { return [0] }
        guard let hour = found[first + 1].flatMap({ Int($0) }), hour < 25 else { return [] }
        let minute = found[first + 2].flatMap { Int($0) } ?? 0
        guard minute < 60 else { return [] }
        let half = hour % 12 * 60 + minute
        switch found[first + 3] {
        case "a": return [half]
        case "p": return [half + 720]
        default: return hour > 12 || hour == 0 ? [DialClock.wrap(hour * 60 + minute)] : [half, half + 720]
        }
    }

    private static func groups(_ pattern: String, in text: String) -> [String?]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).map { i in Range(match.range(at: i), in: text).map { String(text[$0]) } }
    }
}
