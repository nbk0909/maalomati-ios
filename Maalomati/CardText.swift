import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Values read from a civil ID (front and back). Nothing is saved: the form is filled for review.
struct ScanResult {
    var civilId = ""
    var cardNumber = ""
    var firstName = ""
    var secondName = ""
    var thirdName = ""
    var lastName = ""
    var fullName = ""
    var nameEnglish = ""
    var nationality = ""
    var gender = ""
    var bloodType = ""
    var birthDate: String?
    var expiryDate: String?
    var area = ""
    var block = ""
    var street = ""
    var plot = ""
    var paci = ""
    var sponsor = ""
    var occupation = ""
    var floor = ""
    var unit = ""
    var housingType = ""
    var passport: PassportScan?  // set when a passport data page was read
#if canImport(UIKit)
    var face: UIImage?
#else
    var face: Data?
#endif
    var notes: [String] = []

    mutating func merge(_ other: ScanResult) {
        func pick(_ a: inout String, _ b: String) { if a.isEmpty { a = b } }
        pick(&civilId, other.civilId); pick(&cardNumber, other.cardNumber)
        if firstName.isEmpty && !other.firstName.isEmpty {
            firstName = other.firstName; secondName = other.secondName; thirdName = other.thirdName; lastName = other.lastName
        }
        pick(&fullName, other.fullName); pick(&nameEnglish, other.nameEnglish)
        pick(&nationality, other.nationality); pick(&gender, other.gender); pick(&bloodType, other.bloodType)
        if birthDate == nil { birthDate = other.birthDate }
        if expiryDate == nil { expiryDate = other.expiryDate }
        pick(&area, other.area); pick(&block, other.block); pick(&street, other.street); pick(&plot, other.plot); pick(&paci, other.paci)
        pick(&sponsor, other.sponsor); pick(&occupation, other.occupation)
        pick(&floor, other.floor); pick(&unit, other.unit); pick(&housingType, other.housingType)
        if face == nil { face = other.face }
        if let more = other.passport {
            if passport == nil { passport = more } else { passport!.merge(more) }
        }
        notes += other.notes
    }

    var summary: [(String, String)] { personSummary + (passport?.summary.map { ("الجواز: " + $0.0, $0.1) } ?? []) }

    var personSummary: [(String, String)] {
        [("الرقم المدني", civilId), ("الرقم المسلسل", cardNumber), ("الاسم", fullName), ("الاسم بالإنجليزي", nameEnglish),
         ("الجنسية", nationality), ("الجنس", gender), ("اسم الكفيل", sponsor), ("المهنة", occupation), ("تاريخ الميلاد", birthDate ?? ""), ("انتهاء البطاقة", expiryDate ?? ""),
         ("فصيلة الدم", bloodType), ("المنطقة", area), ("القطعة", block), ("الشارع", street), ("القسيمة", plot), ("الدور", floor), ("نوع السكن", housingType), ("الوحدة", unit), ("الرقم الآلي", paci)]
            .filter { !$0.1.isEmpty }
    }
}


// MARK: parsing (ported from the Python app's mobile/scan.py, simplified)

enum CardParser {
    /// ISO 3166 alpha-3 code (printed on the card and in the lower lines), the country and the nationality as written
    /// in the program's lists, English names, and other Arabic spellings.
    typealias Country = (code: String, country: String, nationality: String, english: [String], arabic: [String])

    static let countries: [Country] = [
        ("KWT", "الكويت", "كويتي", ["KUWAIT", "KUWAITI"], []),
        ("SAU", "السعودية", "سعودي", ["SAUDI", "SAUDI ARABIA", "SAUDI ARABIAN"], ["المملكة العربية السعودية"]),
        ("BHR", "البحرين", "بحريني", ["BAHRAIN", "BAHRAINI"], []),
        ("QAT", "قطر", "قطري", ["QATAR", "QATARI"], []),
        ("ARE", "الإمارات", "إماراتي", ["UAE", "EMIRATES", "EMIRATI", "UNITED ARAB EMIRATES"], ["الامارات العربية المتحدة"]),
        ("OMN", "عمان", "عماني", ["OMAN", "OMANI"], []),
        ("IRQ", "العراق", "عراقي", ["IRAQ", "IRAQI"], []),
        ("JOR", "الأردن", "أردني", ["JORDAN", "JORDANIAN"], []),
        ("SYR", "سوريا", "سوري", ["SYRIA", "SYRIAN"], ["سورية"]),
        ("LBN", "لبنان", "لبناني", ["LEBANON", "LEBANESE"], []),
        ("PSE", "فلسطين", "فلسطيني", ["PALESTINE", "PALESTINIAN"], []),
        ("EGY", "مصر", "مصري", ["EGYPT", "EGYPTIAN"], []),
        ("SDN", "السودان", "سوداني", ["SUDAN", "SUDANESE"], []),
        ("SSD", "جنوب السودان", "جنوب سوداني", ["SOUTH SUDAN", "SOUTH SUDANESE"], []),
        ("YEM", "اليمن", "يمني", ["YEMEN", "YEMENI"], []),
        ("TUN", "تونس", "تونسي", ["TUNISIA", "TUNISIAN"], []),
        ("DZA", "الجزائر", "جزائري", ["ALGERIA", "ALGERIAN"], []),
        ("MAR", "المغرب", "مغربي", ["MOROCCO", "MOROCCAN"], []),
        ("LBY", "ليبيا", "ليبي", ["LIBYA", "LIBYAN"], []),
        ("MRT", "موريتانيا", "موريتاني", ["MAURITANIA", "MAURITANIAN"], []),
        ("SOM", "الصومال", "صومالي", ["SOMALIA", "SOMALI"], []),
        ("DJI", "جيبوتي", "جيبوتي", ["DJIBOUTI"], []),
        ("COM", "جزر القمر", "قمري", ["COMOROS", "COMORIAN"], []),
        ("IND", "الهند", "هندي", ["INDIA", "INDIAN"], []),
        ("PAK", "باكستان", "باكستاني", ["PAKISTAN", "PAKISTANI"], []),
        ("BGD", "بنغلاديش", "بنغالي", ["BANGLADESH", "BANGLADESHI"], ["بنجلاديش", "بنجالي", "بنغلادش"]),
        ("PHL", "الفلبين", "فلبيني", ["PHILIPPINES", "PHILIPPINE", "FILIPINO", "FILIPINA"], []),
        ("NPL", "نيبال", "نيبالي", ["NEPAL", "NEPALESE", "NEPALI"], []),
        ("LKA", "سريلانكا", "سريلانكي", ["SRI LANKA", "SRI LANKAN", "SRILANKA", "SRILANKAN", "CEYLON"],
         ["سري لانكا", "سيريلانكا", "سرلانكا", "سيلان", "سيلاني"]),
        ("IRN", "إيران", "إيراني", ["IRAN", "IRANIAN"], []),
        ("TUR", "تركيا", "تركي", ["TURKEY", "TURKIYE", "TURKISH"], []),
        ("AFG", "أفغانستان", "أفغاني", ["AFGHANISTAN", "AFGHAN"], []),
        ("ETH", "إثيوبيا", "إثيوبي", ["ETHIOPIA", "ETHIOPIAN"], ["اثيوبيا", "اثيوبي", "حبشي"]),
        ("ERI", "إريتريا", "إريتري", ["ERITREA", "ERITREAN"], []),
        ("IDN", "إندونيسيا", "إندونيسي", ["INDONESIA", "INDONESIAN"], []),
        ("KEN", "كينيا", "كيني", ["KENYA", "KENYAN"], []),
        ("UGA", "أوغندا", "أوغندي", ["UGANDA", "UGANDAN"], []),
        ("TZA", "تنزانيا", "تنزاني", ["TANZANIA", "TANZANIAN"], []),
        ("GHA", "غانا", "غاني", ["GHANA", "GHANAIAN"], []),
        ("NGA", "نيجيريا", "نيجيري", ["NIGERIA", "NIGERIAN"], []),
        ("CMR", "الكاميرون", "كاميروني", ["CAMEROON", "CAMEROONIAN"], []),
        ("SEN", "السنغال", "سنغالي", ["SENEGAL", "SENEGALESE"], []),
        ("MDG", "مدغشقر", "مدغشقري", ["MADAGASCAR", "MALAGASY"], []),
        ("CHN", "الصين", "صيني", ["CHINA", "CHINESE"], []),
        ("VNM", "فيتنام", "فيتنامي", ["VIETNAM", "VIETNAMESE"], []),
        ("THA", "تايلاند", "تايلاندي", ["THAILAND", "THAI"], []),
        ("MMR", "ميانمار (بورما)", "ميانماري", ["MYANMAR", "BURMA", "BURMESE"], ["ميانمار", "بورما"]),
        ("MYS", "ماليزيا", "ماليزي", ["MALAYSIA", "MALAYSIAN"], []),
        ("KOR", "كوريا الجنوبية", "كوري جنوبي", ["KOREA", "KOREAN", "SOUTH KOREA"], []),
        ("JPN", "اليابان", "ياباني", ["JAPAN", "JAPANESE"], []),
        ("USA", "الولايات المتحدة", "أمريكي", ["UNITED STATES", "AMERICAN", "USA"], ["امريكا", "اميركي"]),
        ("GBR", "المملكة المتحدة", "بريطاني", ["UNITED KINGDOM", "BRITISH", "BRITAIN"], ["بريطانيا"]),
        ("CAN", "كندا", "كندي", ["CANADA", "CANADIAN"], []),
        ("AUS", "أستراليا", "أسترالي", ["AUSTRALIA", "AUSTRALIAN"], []),
        ("FRA", "فرنسا", "فرنسي", ["FRANCE", "FRENCH"], []),
        ("DEU", "ألمانيا", "ألماني", ["GERMANY", "GERMAN"], []),
        ("ITA", "إيطاليا", "إيطالي", ["ITALY", "ITALIAN"], []),
        ("ESP", "إسبانيا", "إسباني", ["SPAIN", "SPANISH"], []),
        ("RUS", "روسيا", "روسي", ["RUSSIA", "RUSSIAN"], []),
        ("UKR", "أوكرانيا", "أوكراني", ["UKRAINE", "UKRAINIAN"], []),
        ("BRA", "البرازيل", "برازيلي", ["BRAZIL", "BRAZILIAN"], []),
        ("AZE", "أذربيجان", "أذربيجاني", ["AZERBAIJAN", "AZERBAIJANI"], []),
        ("UZB", "أوزبكستان", "أوزبكي", ["UZBEKISTAN", "UZBEK"], []),
        ("KAZ", "كازاخستان", "كازاخستاني", ["KAZAKHSTAN", "KAZAKH"], []),
        ("BDN", "", "غير محدد الجنسية", ["BIDOON"], ["بدون"]),
        ("XXA", "", "غير محدد الجنسية", ["STATELESS"], []),
    ]

    static let iso3: [String: String] = Dictionary(countries.map { ($0.code, $0.nationality) }, uniquingKeysWith: { a, _ in a })

    static let arabicDigits: [Character: Character] = [
        "٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4", "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9",
        "۰": "0", "۱": "1", "۲": "2", "۳": "3", "۴": "4", "۵": "5", "۶": "6", "۷": "7", "۸": "8", "۹": "9",
    ]

    static func cleanLine(_ line: String) -> String {
        let marks = CharacterSet(charactersIn: "\u{064B}"..."\u{0670}").union(CharacterSet(charactersIn: "\u{0640}\u{200B}\u{200C}\u{200D}\u{200E}\u{200F}\u{061C}\u{202A}\u{202B}\u{202C}\u{202D}\u{202E}"))
        var out = ""
        for scalar in line.unicodeScalars where !marks.contains(scalar) { out.unicodeScalars.append(scalar) }
        out = String(out.map { arabicDigits[$0] ?? $0 })
        return out.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    // MARK: MRZ

    static func checkDigit(_ text: String) -> Character {
        let weights = [7, 3, 1]
        var total = 0
        for (index, ch) in text.enumerated() {
            var value = 0
            if let d = ch.wholeNumberValue, ch.isASCII { value = d } else if ch >= "A" && ch <= "Z" { value = Int(ch.asciiValue! - 55) }
            total += value * weights[index % 3]
        }
        return Character(String(total % 10))
    }

    static func digits(_ text: String) -> String {
        let map: [Character: Character] = ["O": "0", "Q": "0", "D": "0", "I": "1", "l": "1", "L": "1", "Z": "2", "S": "5", "B": "8", "G": "6", "T": "7"]
        return String(text.map { map[$0] ?? $0 })
    }

    static func mrzDate(_ raw: String, future: Bool) -> String? {
        let text = digits(raw)
        guard text.count == 6, text.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        let yy = Int(text.prefix(2))!, mm = Int(text.dropFirst(2).prefix(2))!, dd = Int(text.suffix(2))!
        let thisYear = Calendar(identifier: .gregorian).component(.year, from: Date()) % 100
        let century = future ? (yy < 70 ? 2000 : 1900) : (yy > thisYear ? 1900 : 2000)
        return validDate(century + yy, mm, dd)
    }

    static func validDate(_ y: Int, _ m: Int, _ d: Int) -> String? {
        var parts = DateComponents()
        parts.year = y; parts.month = m; parts.day = d
        let calendar = Calendar(identifier: .gregorian)
        guard (1...12).contains(m), (1...31).contains(d), let date = calendar.date(from: parts),
              calendar.component(.day, from: date) == d else { return nil }
        return Day.iso(date)
    }

    static func cleanMRZ(_ line: String) -> String {
        var text = line.uppercased()
        for wrong in ["«", "‹", "(", "{", "[", "≤", "‘", "’"] { text = text.replacingOccurrences(of: wrong, with: "<") }
        text = String(text.filter { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "<" })
        // a filler run at the end read as K or C
        if let range = text.range(of: "[KC<]{3,}$", options: .regularExpression) {
            let run = String(text[range])
            if let lt = run.firstIndex(of: "<") {
                let cut = text.distance(from: text.startIndex, to: range.lowerBound) + run.distance(from: run.startIndex, to: lt)
                text = String(text.prefix(cut)) + String(repeating: "<", count: text.count - cut)
            } else if run.count >= 5 {
                text = String(text[..<range.lowerBound]) + String(repeating: "<", count: run.count)
            }
        }
        return text
    }

    static func names(_ field: String) -> String {
        let parts = field.components(separatedBy: "<<")
        let surname = parts[0].replacingOccurrences(of: "<", with: " ").trimmingCharacters(in: .whitespaces)
        let given = parts.count > 1 ? parts[1...].joined(separator: " ").replacingOccurrences(of: "<", with: " ").trimmingCharacters(in: .whitespaces) : ""
        return [given, surname].filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func sub(_ s: String, _ from: Int, _ to: Int) -> String {
        let chars = Array(s)
        guard from < chars.count else { return "" }
        return String(chars[from..<min(to, chars.count)])
    }

    /// TD1 (civil ID back, three lines of 30).
    static func parseTD1(_ lines: [String]) -> ScanResult? {
        let cleaned = lines.map(cleanMRZ).filter { $0.count >= 26 }
        guard cleaned.count >= 3 else { return nil }
        for i in 0..<(cleaned.count - 2) {
            let a = cleaned[i], b = cleaned[i + 1], c = cleaned[i + 2]
            guard let first = a.first, "ICA".contains(first), a.contains("<"), c.contains("<<"),
                  [a, b, c].allSatisfy({ (26...34).contains($0.count) }) else { continue }
            let l1 = String(a.prefix(30)).padding(toLength: 30, withPad: "<", startingAt: 0)
            let l2 = String(b.prefix(30)).padding(toLength: 30, withPad: "<", startingAt: 0)
            let l3 = String(c.prefix(30)).padding(toLength: 30, withPad: "<", startingAt: 0)
            var r = ScanResult()
            let docField = sub(l1, 5, 14)
            r.cardNumber = docField.replacingOccurrences(of: "<", with: "")
            if String(checkDigit(docField)) != digits(sub(l1, 14, 15)) {
                r.notes.append("الرقم المسلسل من السطور السفلية: راجعه")
            }
            let optional = digits((sub(l1, 15, 30) + sub(l2, 18, 29)).replacingOccurrences(of: "<", with: ""))
            if let range = optional.range(of: "[1-3][0-9]{11}", options: .regularExpression) { r.civilId = String(optional[range]) }
            r.birthDate = mrzDate(sub(l2, 0, 6), future: false)
            r.gender = ["M": "ذكر", "F": "أنثى"][sub(l2, 7, 8)] ?? ""
            let exp = sub(l2, 8, 14)
            r.expiryDate = mrzDate(exp, future: true)
            if r.expiryDate != nil, String(checkDigit(digits(exp))) != digits(sub(l2, 14, 15)) {
                r.notes.append("تاريخ الانتهاء من السطور السفلية: راجعه")
            }
            r.nationality = iso3[sub(l2, 15, 18).replacingOccurrences(of: "<", with: "")] ?? ""
            r.nameEnglish = names(l3)
            return r
        }
        return nil
    }

    // MARK: printed text

    static func normAr(_ text: String) -> String {
        let map: [Character: Character] = ["ة": "ه", "أ": "ا", "إ": "ا", "آ": "ا", "ى": "ي", "ؤ": "و", "ئ": "ي"]
        return String(text.filter { $0 != "ـ" }.map { map[$0] ?? $0 })  // tatweel stretches labels such as «العنـــوان»
    }

    static func arabicWords(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: "\u{0600}"..."\u{06FF}").inverted).filter { !$0.isEmpty }
    }

    static func firstMatch(_ pattern: String, in text: String, group: Int = 1) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let m = regex.firstMatch(in: text, range: range), m.numberOfRanges > group,
              let r = Range(m.range(at: group), in: text) else { return nil }
        return String(text[r])
    }

    static func dates(_ text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: "(\\d{1,2})\\s*[/\\-.]\\s*(\\d{1,2})\\s*[/\\-.]\\s*(\\d{4})|(\\d{4})\\s*[/\\-.]\\s*(\\d{1,2})\\s*[/\\-.]\\s*(\\d{1,2})") else { return [] }
        var out: [String] = []
        for m in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            func g(_ i: Int) -> Int? { Range(m.range(at: i), in: text).flatMap { Int(text[$0]) } }
            let date = g(1) != nil ? validDate(g(3)!, g(2)!, g(1)!) : validDate(g(4)!, g(5)!, g(6)!)
            if let date, date > "1900", date < "2100", !out.contains(date) { out.append(date) }
        }
        return out
    }

    static let divine: Set<String> = Set(["الله", "الرحمن", "الرحيم", "الكريم", "العال", "العزيز", "الحميد", "اللطيف", "الغني", "القادر",
                                           "الرزاق", "الدين", "الاسلام"].map(normAr))
    static let prefixes = ["عبد", "ابو", "بو"]

    /// [first, second, third, family] with compound names kept together («عبد الله»).
    static func nameParts(_ words: [String]) -> [String] {
        var merged: [String] = []
        var i = 0
        while i < words.count {
            let key = normAr(words[i])
            if i + 1 < words.count, prefixes.contains(key) || divine.contains(normAr(words[i + 1])) && key.count <= 4 {
                merged.append(words[i] + (key == "عبد" ? "" : " ") + words[i + 1])
                i += 2
                continue
            }
            merged.append(words[i])
            i += 1
        }
        switch merged.count {
        case 0: return ["", "", "", ""]
        case 1: return [merged[0], "", "", ""]
        case 2: return [merged[0], "", "", merged[1]]
        case 3: return [merged[0], merged[1], "", merged[2]]
        default: return Array(merged[0..<3]) + [merged[3...].joined(separator: " ")]
        }
    }

    static let labelWords: Set<String> = Set(["الاسم", "الجنسيه", "الجنس", "تاريخ", "الميلاد", "الانتهاء", "الرقم", "المدني",
                                               "دوله", "الكويت", "البطاقه", "المدنيه", "بطاقه", "مدنيه", "الهيئه", "العامه",
                                               "للمعلومات", "ذكر", "انثي", "رقم", "الجواز"].map(normAr))

    // MARK: nationality, gender, sponsor

    static func lev(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        if x.isEmpty { return y.count }
        if y.isEmpty { return x.count }
        var previous = Array(0...y.count)
        for i in 1...x.count {
            var current = [i] + Array(repeating: 0, count: y.count)
            for j in 1...y.count {
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1))
            }
            previous = current
        }
        return previous[y.count]
    }

    /// Normalized Arabic (or English) text -> nationality as written in the program's list.
    static let nationalityIndex: [String: String] = {
        var index: [String: String] = [:]
        func add(_ key: String, _ value: String) {
            let k = Rules.normalize(key)
            if !k.isEmpty, index[k] == nil { index[k] = value }
        }
        for c in countries {
            add(c.nationality, c.nationality)
            if !c.country.isEmpty { add(c.country, c.nationality) }
            for a in c.arabic { add(a, c.nationality) }
        }
        for n in Lists.nationalities { add(n, n) }
        return index
    }()

    static let englishIndex: [String: String] = {
        var index: [String: String] = [:]
        for c in countries {
            for e in c.english { index[e.uppercased().filter { $0.isLetter }] = c.nationality }
        }
        return index
    }()

    /// One Arabic word or phrase: exact, feminine («سريلانكية»), with «ال», a country name («سريلانكا»), or one letter off.
    static func arabicNationality(_ text: String) -> String? {
        let key = Rules.normalize(text)
        guard key.count >= 3 else { return nil }
        var candidates = [key]
        if key.hasPrefix("ال") && key.count > 4 { candidates.append(String(key.dropFirst(2))) }
        for c in candidates where c.hasSuffix("يه") && c.count > 4 { candidates.append(String(c.dropLast())) }
        for c in candidates { if let hit = nationalityIndex[c] { return hit } }
        for c in candidates where c.count >= 5 {
            let near = nationalityIndex.filter { abs($0.key.count - c.count) <= 1 && lev($0.key, c) <= 1 }
            let values = Set(near.values)
            if values.count == 1 { return values.first }
        }
        return nil
    }

    static func latinTokens(_ text: String) -> [String] {
        text.uppercased().components(separatedBy: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZ").inverted).filter { !$0.isEmpty }
    }

    /// Nationality from the value part of a labelled row: Arabic words, then the ISO code or English name.
    static func nationality(from words: [String], latin: String) -> String {
        if words.count >= 2 {  // «جنوب سوداني», «سري لانكا», «غير محدد الجنسية»
            for size in stride(from: min(3, words.count), through: 2, by: -1) {
                for start in 0...(words.count - size) {
                    if let hit = nationalityIndex[Rules.normalize(words[start..<start + size].joined())] { return hit }
                }
            }
        }
        for word in words { if let hit = arabicNationality(word) { return hit } }
        let tokens = latinTokens(latin).filter { !["NATIONALITY", "NATIONAL", "NATION", "ITY", "NO"].contains($0) }
        for token in tokens where token.count == 3 { if let hit = iso3[token] { return hit } }
        for (i, token) in tokens.enumerated() {
            if let hit = englishIndex[token] { return hit }
            if i + 1 < tokens.count, let hit = englishIndex[token + tokens[i + 1]] { return hit }
        }
        return ""
    }

    static func isNationalityLabel(_ word: String) -> Bool {
        let key = Rules.normalize(word)
        return key.count >= 6 && lev(key, "الجنسيه") <= 1
    }

    static func isNationalityRow(_ row: String) -> Bool {
        row.uppercased().contains("NATIONAL") || arabicWords(row).contains(where: isNationalityLabel)
    }

    static func nationalityValue(_ row: String) -> String {
        let words = arabicWords(row).filter { !isNationalityLabel($0) }
        let latin = row.uppercased().replacingOccurrences(of: "NATIONALITY", with: " ")
        return nationality(from: words, latin: latin)
    }

    static let femaleWords: Set<String> = Set(["انثى", "أنثى", "انثي", "انتي", "انثا", "انتى", "اتثى", "إنثى"].map { Rules.normalize($0) })
    static let maleWords: Set<String> = Set(["ذكر", "دكر", "زكر", "ذكور"].map { Rules.normalize($0) })

    static func isSexRow(_ row: String) -> Bool {
        let upper = row.uppercased()
        if upper.range(of: "\\b(SEX|GENDER)\\b", options: .regularExpression) != nil { return true }
        return arabicWords(row).contains { Rules.normalize($0) == "الجنس" || Rules.normalize($0) == "النوع" }
    }

    /// «ذكر» / «أنثى», and on a labelled row also «M» / «F» / «MALE» / «FEMALE».
    static func gender(in row: String, english: Bool) -> String {
        let words = Set(arabicWords(row).map { Rules.normalize($0) })
        if !words.isDisjoint(with: femaleWords) { return "أنثى" }
        if !words.isDisjoint(with: maleWords) { return "ذكر" }
        let tokens = latinTokens(row)
        if tokens.contains("FEMALE") { return "أنثى" }
        if tokens.contains("MALE") { return "ذكر" }
        guard english else { return "" }
        let letters = tokens.filter { !["SEX", "GENDER"].contains($0) }
        if letters.contains("F") && !letters.contains("M") { return "أنثى" }
        if letters.contains("M") && !letters.contains("F") { return "ذكر" }
        return ""
    }

    static let sponsorLabels: Set<String> = Set(["اسم", "الكفيل", "كفيل", "صاحب", "العمل", "جهه", "الاسم"].map { Rules.normalize($0) })

    static func isSponsorRow(_ row: String) -> Bool {
        let upper = row.uppercased()
        if upper.contains("SPONSOR") || upper.contains("EMPLOYER") { return true }
        let words = arabicWords(row).map { Rules.normalize($0) }
        if words.contains("الكفيل") || words.contains("كفيل") { return true }
        return Rules.normalize(row).contains("صاحبالعمل")
    }

    static func sponsorValue(_ row: String) -> String {
        let words = arabicWords(row).filter { !sponsorLabels.contains(Rules.normalize($0)) }
        if !words.isEmpty { return words.joined(separator: " ") }
        let latin = latinTokens(row).filter { $0.count >= 2 && !["SPONSOR", "EMPLOYER", "NAME", "SPONSORS"].contains($0) }
        return latin.joined(separator: " ")
    }

    static let fieldLabels: [String] = ["الاسم", "الجنسيه", "الجنس", "الميلاد", "الانتهاء", "المدني", "الجواز", "الكفيل", "الاصدار", "فصيله",
                                        "المهنه", "العنوان", "القطعه", "قسيمه", "الدور", "الوحده", "الالي", "المسلسل"]

    /// «المهنة: مساح ارضيات / مباني» — the text after the label, without stray numbers read from beside it.
    static func occupationValue(_ row: String) -> String? {
        let text = row.filter { $0 != "ـ" }
        guard let range = text.range(of: "المهن[ةه]", options: .regularExpression) else { return nil }
        var rest = String(text[range.upperBound...])
        for stop in ["فصيل[ةه]", "الرقم", "المدني"] {
            if let r = rest.range(of: stop, options: .regularExpression) { rest = String(rest[..<r.lowerBound]) }
        }
        rest = rest.replacingOccurrences(of: "[0-9٠-٩:：]", with: " ", options: .regularExpression)
        return rest.split(separator: " ").joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " /-"))
    }

    /// The line printed under the occupation on the back: the employer (the sponsor of a non-Kuwaiti).
    static func employerLine(_ row: String) -> String? {
        if hasLabel(row) || row.contains(":") { return nil }
        let words = arabicWords(row)
        let digits = row.filter(\.isNumber).count
        guard words.count >= 2, digits <= 2 else { return nil }
        return words.joined(separator: " ")
    }

    /// A row that is itself a field label (so it is not the value of the row above it).
    static func hasLabel(_ row: String) -> Bool {
        let upper = row.uppercased()
        for word in ["NAME", "NATIONAL", "SEX", "BIRTH", "EXPIR", "PASSPORT", "CIVIL", "SPONSOR", "BLOOD"] where upper.contains(word) { return true }
        let words = arabicWords(row).map { Rules.normalize($0) }
        return words.contains { word in fieldLabels.contains { lev($0, word) <= (word.count >= 6 ? 1 : 0) } }
    }

    static func parse(_ raw: [String]) -> ScanResult {
        let rows = raw.map(cleanLine).filter { !$0.isEmpty }
        var r = parseTD1(raw) ?? ScanResult()
        let all = rows.joined(separator: " ")

        for (index, row) in rows.enumerated() {
            let n = normAr(row)
            let upper = row.uppercased()
            let next: String? = index + 1 < rows.count && !hasLabel(rows[index + 1]) ? rows[index + 1] : nil
            // civil ID
            if r.civilId.isEmpty, n.contains("المدني") || upper.contains("CIVIL") {
                if let id = firstMatch("(?<!\\d)([1-3]\\d{11})(?!\\d)", in: row.replacingOccurrences(of: " ", with: "")) { r.civilId = id }
            }
            if n.contains("الميلاد") || upper.contains("BIRTH"), r.birthDate == nil { r.birthDate = dates(row).first }
            if n.contains("الانتهاء") || upper.contains("EXPIR"), r.expiryDate == nil { r.expiryDate = dates(row).first }
            if r.nationality.isEmpty, isNationalityRow(row) {
                r.nationality = nationalityValue(row)
                if r.nationality.isEmpty, let next { r.nationality = nationalityValue(next) }
            }
            if r.gender.isEmpty, isSexRow(row) {
                r.gender = gender(in: row, english: true)
                if r.gender.isEmpty, let next { r.gender = gender(in: next, english: true) }
            }
            if r.sponsor.isEmpty, isSponsorRow(row) {
                r.sponsor = sponsorValue(row)
                if r.sponsor.isEmpty, let next { r.sponsor = sponsorValue(next) }
            }
            if r.occupation.isEmpty, let value = occupationValue(row) {
                var lineAfter = index + 1
                if value.isEmpty, let next {  // value printed on the next row
                    r.occupation = occupationValue("المهنة " + next) ?? ""
                    lineAfter += 1
                } else {
                    r.occupation = value
                }
                if r.sponsor.isEmpty, lineAfter < rows.count, let employer = employerLine(rows[lineAfter]) {
                    r.sponsor = employer
                }
            }
            if r.floor.isEmpty, let v = firstMatch("(?:^|\\s)الدور\\s*[:：]?\\s*(\\d{1,3})", in: n) { r.floor = v }
            if r.unit.isEmpty, let v = firstMatch("(?:^|\\s)الرقم\\s*[:：]\\s*(\\d{1,5})", in: n) { r.unit = v }
            if r.housingType.isEmpty, let v = firstMatch("الوحده\\s*[:：]?\\s*([\\u0600-\\u06FF]+)", in: n) {
                r.housingType = Lists.housingTypes.first { Rules.normalize($0) == Rules.normalize(v) } ?? v
            }
            if r.fullName.isEmpty, n.hasPrefix("الاسم") || arabicWords(row).first.map({ normAr($0) == "الاسم" }) == true {
                let words = arabicWords(row).filter { !labelWords.contains(normAr($0)) }
                if words.count >= 2 {
                    let parts = nameParts(words)
                    r.firstName = parts[0]; r.secondName = parts[1]; r.thirdName = parts[2]; r.lastName = parts[3]
                    r.fullName = parts.filter { !$0.isEmpty }.joined(separator: " ")
                }
            }
            if r.nameEnglish.isEmpty, let range = upper.range(of: "\\bNAME\\b", options: .regularExpression) {
                let rest = upper[range.upperBound...].components(separatedBy: CharacterSet.uppercaseLetters.inverted).filter { $0.count >= 2 }
                if rest.count >= 2 { r.nameEnglish = rest.joined(separator: " ") }
            }
            // back side
            if r.cardNumber.isEmpty, n.contains("المسلسل") || upper.contains("SERIAL") {
                if let serial = firstMatch("(\\d{5,15})", in: row) { r.cardNumber = serial }
            }
            if r.paci.isEmpty, n.contains("الالي") {
                if let paci = firstMatch("(?<!\\d)(\\d{8})(?!\\d)", in: row) { r.paci = paci }
            }
            if r.block.isEmpty, let v = firstMatch("(?:القطعه|قطعه)\\s*[:：]?\\s*(\\d{1,3})", in: n) { r.block = v }
            if r.plot.isEmpty, let v = firstMatch("(?:القسيمه|قسيمه|المبني|مبني|المنزل)\\s*[:：]?\\s*(\\d{1,5}[A-Za-z\\u0600-\\u06FF]?)", in: n) { r.plot = v }
            if r.street.isEmpty, let v = firstMatch("(?:الشارع|شارع)\\s*[:：]?\\s*([^:：]{1,30}?)(?=\\s*(?:الجاده|جاده|القسيمه|قسيمه|المبني|مبني|$))", in: n) {
                r.street = v.trimmingCharacters(in: .whitespaces)
            }
            if r.area.isEmpty, let v = firstMatch("(?:المنطقه|العنوان)\\s*[:：]?\\s*([\\u0600-\\u06FF ]{2,30})", in: n) {
                let words = arabicWords(v)
                for size in stride(from: min(words.count, 3), through: 1, by: -1) {
                    let (area, _) = Catalog.resolveArea(words.prefix(size).joined(separator: " "))
                    if !area.isEmpty { r.area = area; break }
                }
                if r.area.isEmpty {  // not in the area list: keep the words up to the next label, e.g. «خيطان» in «العنوان: خيطان القطعة:6»
                    let stops: Set<String> = ["القطعه", "قطعه", "الشارع", "شارع", "الجاده", "جاده", "قسيمه", "القسيمه"]
                    let kept = words.prefix { !stops.contains($0) }.prefix(3)
                    r.area = kept.joined(separator: " ")
                }
            }
            if r.bloodType.isEmpty, n.contains("فصيله") {
                let t = upper.replacingOccurrences(of: "0", with: "O").replacingOccurrences(of: "موجب", with: "+").replacingOccurrences(of: "سالب", with: "-")
                if let group = firstMatch("(AB|A|B|O)\\s*([+\\-])|([+\\-])\\s*(AB|A|B|O)", in: t, group: 0) {
                    let letters = group.filter { "ABO".contains($0) }
                    let sign = group.first { "+-".contains($0) }.map(String.init) ?? ""
                    r.bloodType = letters + sign
                }
            }
        }
        if r.gender.isEmpty {  // «ذكر» / «أنثى» printed without a readable label
            for row in rows {
                let value = gender(in: row, english: false)
                if !value.isEmpty { r.gender = value; break }
            }
        }
        if r.nationality.isEmpty {  // only the code was read, e.g. «LKA», without its label
            let codes = rows.flatMap { latinTokens($0) }.filter { $0.count == 3 && !["KWT", "ARE", "CAN", "COM", "MAR"].contains($0) && iso3[$0] != nil }  // skip codes that are also English words or month names
            if let code = codes.first, let value = iso3[code] {
                r.nationality = value
                r.notes.append("الجنسية مستنتجة من الرمز \(code): راجعها")
            }
        }
        if r.civilId.isEmpty, let id = firstMatch("(?<!\\d)([1-3]\\d{11})(?!\\d)", in: all.replacingOccurrences(of: " ", with: "")) { r.civilId = id }
        if r.expiryDate == nil {
            let tenYearsAgo = Day.iso(Calendar.current.date(byAdding: .year, value: -10, to: Date())) ?? ""
            if let latest = dates(all).filter({ $0 > tenYearsAgo }).max(), latest > Day.todayISO || r.birthDate != latest {
                r.expiryDate = latest
                r.notes.append("تاريخ الانتهاء مستنتج: راجعه")
            }
        }
        return r
    }
}

