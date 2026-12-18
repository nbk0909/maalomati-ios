import Foundation

/// Values read from a passport's data page. Nothing is saved: the form is filled for review.
struct PassportScan: Equatable {
    var number = ""
    var nameEnglish = ""
    var nationality = ""      // as written in the program's nationality list
    var issuingCountry = ""   // as written in the program's country list
    var gender = ""
    var birthDate: String?
    var expiryDate: String?
    var issueDate: String?
    var issuePlace = ""       // matched to the program's issue-place list
    var issuePlaceRead = ""   // the words read, when they match nothing in the list
    var fromMRZ = false
    var notes: [String] = []

    var isEmpty: Bool { number.isEmpty && expiryDate == nil && issueDate == nil && nameEnglish.isEmpty }

    mutating func merge(_ other: PassportScan) {
        func pick(_ a: inout String, _ b: String) { if a.isEmpty { a = b } }
        pick(&number, other.number); pick(&nameEnglish, other.nameEnglish); pick(&nationality, other.nationality)
        pick(&issuingCountry, other.issuingCountry); pick(&gender, other.gender)
        pick(&issuePlace, other.issuePlace); pick(&issuePlaceRead, other.issuePlaceRead)
        if birthDate == nil { birthDate = other.birthDate }
        if expiryDate == nil { expiryDate = other.expiryDate }
        if issueDate == nil { issueDate = other.issueDate }
        fromMRZ = fromMRZ || other.fromMRZ
        for note in other.notes where !notes.contains(note) { notes.append(note) }
        if fromMRZ { notes.removeAll { $0 == PassportScan.noMRZNote } }
        if issueDate != nil { notes.removeAll { $0 == PassportScan.noIssueDateNote } }
    }

    static let noMRZNote = "لم تُقرأ السطور السفلية للجواز: راجع الأرقام والتواريخ"
    static let noIssueDateNote = "ما قدرت أقرأ تاريخ الإصدار (السطور السفلية لا تحتويه): أدخله يدوياً أو صوّر الصفحة بإضاءة أوضح"

    var summary: [(String, String)] {
        [("رقم الجواز", number), ("الاسم بالإنجليزي", nameEnglish), ("الجنسية", nationality), ("دولة الإصدار", issuingCountry),
         ("الجنس", gender), ("تاريخ الميلاد", birthDate ?? ""), ("تاريخ الإصدار", issueDate ?? ""), ("تاريخ الانتهاء", expiryDate ?? ""),
         ("مكان الإصدار", issuePlace.isEmpty ? issuePlaceRead : issuePlace)]
            .filter { !$0.1.isEmpty }
    }
}

enum PassportParser {
    /// ISO 3166 alpha-3 -> country as written in the program's list (plus the one-letter code Germany uses).
    static let countryByCode: [String: String] = {
        var map: [String: String] = ["D": "ألمانيا"]
        for c in CardParser.countries where !c.country.isEmpty { map[c.code] = c.country }
        return map
    }()

    static func nationality(code: String) -> String {
        if code == "D" { return "ألماني" }
        return CardParser.iso3[code] ?? ""
    }

    // MARK: MRZ (TD3: two lines of 44)

    /// Fixes letters read in place of digits (and the other way round) in a field that should be digits.
    static func digitsOnly(_ text: String) -> String { CardParser.digits(text) }

    static func check(_ field: String, _ digit: String) -> Bool {
        String(CardParser.checkDigit(field)) == digitsOnly(digit)
    }

    static func parseTD3(_ lines: [String]) -> PassportScan? {
        let cleaned = lines.map(CardParser.cleanMRZ).filter { $0.count >= 30 }
        guard cleaned.count >= 2 else { return nil }
        for i in 0..<(cleaned.count - 1) {
            let a = cleaned[i], b = cleaned[i + 1]
            guard a.hasPrefix("P"), a.contains("<<"), (36...50).contains(a.count), (36...50).contains(b.count) else { continue }
            let l1 = String(a.prefix(44)).padding(toLength: 44, withPad: "<", startingAt: 0)
            let l2 = String(b.prefix(44)).padding(toLength: 44, withPad: "<", startingAt: 0)
            // the second line starts with the number and has the birth date at 13..19
            guard CardParser.mrzDate(CardParser.sub(l2, 13, 19), future: false) != nil
                    || CardParser.mrzDate(CardParser.sub(l2, 21, 27), future: true) != nil else { continue }
            var r = PassportScan()
            r.fromMRZ = true
            let issuer = CardParser.sub(l1, 2, 5).replacingOccurrences(of: "<", with: "")
            r.issuingCountry = countryByCode[issuer] ?? ""
            r.nameEnglish = CardParser.names(CardParser.sub(l1, 5, 44))

            let numberField = CardParser.sub(l2, 0, 9)
            let numberCheck = CardParser.sub(l2, 9, 10)
            var number = numberField
            if !check(number, numberCheck) {
                // letters read as digits or digits read as letters: try the digit reading
                let alt = digitsOnly(numberField)
                if check(alt, numberCheck) { number = alt } else { r.notes.append("رقم الجواز من السطور السفلية: راجعه") }
            }
            r.number = number.replacingOccurrences(of: "<", with: "")

            let natCode = CardParser.sub(l2, 10, 13).replacingOccurrences(of: "<", with: "")
            r.nationality = nationality(code: natCode)
            let birth = CardParser.sub(l2, 13, 19)
            r.birthDate = CardParser.mrzDate(birth, future: false)
            if r.birthDate != nil, !check(digitsOnly(birth), CardParser.sub(l2, 19, 20)) {
                r.notes.append("تاريخ الميلاد من السطور السفلية: راجعه")
            }
            r.gender = ["M": "ذكر", "F": "أنثى"][CardParser.sub(l2, 20, 21)] ?? ""
            let expiry = CardParser.sub(l2, 21, 27)
            r.expiryDate = CardParser.mrzDate(expiry, future: true)
            if r.expiryDate != nil, !check(digitsOnly(expiry), CardParser.sub(l2, 27, 28)) {
                r.notes.append("تاريخ الانتهاء من السطور السفلية: راجعه")
            }
            return r
        }
        return nil
    }

    // MARK: dates printed on the page

    static let months: [String: Int] = [
        "JAN": 1, "JANUARY": 1, "JANV": 1, "JANVIER": 1,
        "FEB": 2, "FEBRUARY": 2, "FEV": 2, "FEVR": 2, "FEVRIER": 2,
        "MAR": 3, "MARCH": 3, "MARS": 3,
        "APR": 4, "APRIL": 4, "AVR": 4, "AVRIL": 4,
        "MAY": 5, "MAI": 5,
        "JUN": 6, "JUNE": 6, "JUIN": 6,
        "JUL": 7, "JULY": 7, "JUIL": 7, "JUILLET": 7,
        "AUG": 8, "AUGUST": 8, "AOU": 8, "AOUT": 8,
        "SEP": 9, "SEPT": 9, "SEPTEMBER": 9, "SEPTEMBRE": 9,
        "OCT": 10, "OCTOBER": 10, "OCTOBRE": 10,
        "NOV": 11, "NOVEMBER": 11, "NOVEMBRE": 11,
        "DEC": 12, "DECEMBER": 12, "DECEMBRE": 12,
    ]

    static let arabicMonths: [String: Int] = {
        let names: [(String, Int)] = [
            ("يناير", 1), ("فبراير", 2), ("مارس", 3), ("ابريل", 4), ("أبريل", 4), ("مايو", 5), ("يونيو", 6), ("يوليو", 7),
            ("اغسطس", 8), ("أغسطس", 8), ("سبتمبر", 9), ("اكتوبر", 10), ("أكتوبر", 10), ("نوفمبر", 11), ("ديسمبر", 12),
            ("كانون الثاني", 1), ("شباط", 2), ("اذار", 3), ("آذار", 3), ("نيسان", 4), ("ايار", 5), ("أيار", 5), ("حزيران", 6),
            ("تموز", 7), ("اب", 8), ("آب", 8), ("ايلول", 9), ("أيلول", 9), ("تشرين الاول", 10), ("تشرين الأول", 10),
            ("تشرين الثاني", 11), ("كانون الاول", 12), ("كانون الأول", 12),
        ]
        var map: [String: Int] = [:]
        for (name, month) in names { map[Rules.normalize(name)] = month }
        return map
    }()

    static func year(_ text: String) -> Int? {
        guard let y = Int(text) else { return nil }
        if text.count == 4 { return y }
        guard text.count == 2 else { return nil }
        let thisYear = Calendar(identifier: .gregorian).component(.year, from: Date()) % 100
        return y <= thisYear + 15 ? 2000 + y : 1900 + y
    }

    /// Every date in a row: 12/03/2020, 2020-03-12, 12.03.2020, «12 MAR 2020», «12 MAR/MARS 20», «12 مارس 2020».
    static func dates(_ row: String) -> [String] {
        var out = CardParser.dates(row)
        let upper = row.uppercased()
            .replacingOccurrences(of: "É", with: "E").replacingOccurrences(of: "Û", with: "U").replacingOccurrences(of: "Ê", with: "E")
        if let regex = try? NSRegularExpression(pattern: "(?<![0-9])([0-9]{1,2})\\s*[-/.]?\\s*([A-Z]{3,9})(?:\\s*/\\s*[A-Z]{3,9})?\\s*[-/.]?\\s*([0-9]{4}|[0-9]{2})(?![0-9])") {
            for m in regex.matches(in: upper, range: NSRange(upper.startIndex..., in: upper)) {
                guard let dr = Range(m.range(at: 1), in: upper), let mr = Range(m.range(at: 2), in: upper), let yr = Range(m.range(at: 3), in: upper),
                      let day = Int(upper[dr]), let month = months[String(upper[mr])], let y = year(String(upper[yr])),
                      let date = CardParser.validDate(y, month, day), !out.contains(date) else { continue }
                out.append(date)
            }
        }
        // Arabic month names
        let words = row.split(separator: " ").map(String.init)
        for (i, word) in words.enumerated() {
            guard let day = Int(word), (1...31).contains(day) else { continue }
            for size in [2, 1] where i + size + 1 < words.count {
                let name = Rules.normalize(words[(i + 1)...(i + size)].joined(separator: " "))
                guard let month = arabicMonths[name], let y = year(words[i + size + 1]),
                      let date = CardParser.validDate(y, month, day) else { continue }
                if !out.contains(date) { out.append(date) }
                break
            }
        }
        return out
    }

    // MARK: labels

    static func isIssueDateRow(_ row: String) -> Bool {
        let upper = row.uppercased()
        if upper.contains("ISSU") && (upper.contains("DATE") || upper.contains("DT")) && !upper.contains("PLACE") { return true }
        if upper.contains("DELIVRANCE") || upper.contains("DÉLIVRANCE") { return true }
        let n = Rules.normalize(row)
        return n.contains("تاريخالاصدار") || n.contains("تاريخاصدار") || n.contains("تاريخالاصدر") || n.contains("تاريخالصدور")
    }

    static func isExpiryRow(_ row: String) -> Bool {
        let upper = row.uppercased()
        let n = Rules.normalize(row)
        return upper.contains("EXPIR") || upper.contains("VALID UNTIL") || n.contains("الانتهاء") || n.contains("انتهاء")
    }

    static func isBirthRow(_ row: String) -> Bool {
        let upper = row.uppercased()
        return upper.contains("BIRTH") || Rules.normalize(row).contains("الميلاد")
    }

    static func isPlaceRow(_ row: String) -> Bool {
        let upper = row.uppercased()
        if upper.contains("PLACE OF ISSUE") || upper.contains("ISSUING AUTHORITY") || upper.contains("AUTHORITY") { return true }
        let n = Rules.normalize(row)
        return n.contains("مكانالاصدار") || n.contains("جههالاصدار") || n.contains("مصدره")
    }

    static let placeIndex: [String: String] = {
        var index: [String: String] = [:]
        for place in Lists.passportIssuePlaces { index[Rules.normalize(place)] = index[Rules.normalize(place)] ?? place }
        for c in CardParser.countries where !c.country.isEmpty {
            for e in c.english { index[Rules.normalize(e)] = index[Rules.normalize(e)] ?? c.country }
        }
        index[Rules.normalize("KUWAIT CITY")] = "مدينة الكويت"
        return index
    }()

    static let placeLabelWords: Set<String> = Set(["مكان", "الاصدار", "جهه", "تاريخ", "PLACE", "OF", "ISSUE", "ISSUING", "AUTHORITY", "DATE", "LIEU", "DE", "DELIVRANCE"].map { Rules.normalize($0) })

    /// The place written after (or under) the label, matched to the program's list where it can be.
    static func place(_ row: String) -> (matched: String, read: String) {
        let words = row.split(whereSeparator: { $0.isWhitespace || $0 == ":" || $0 == "/" })
            .map(String.init)
            .filter { !placeLabelWords.contains(Rules.normalize($0)) && !$0.contains(where: \.isNumber) }
        guard !words.isEmpty else { return ("", "") }
        for size in stride(from: min(3, words.count), through: 1, by: -1) {
            for start in 0...(words.count - size) {
                let key = Rules.normalize(words[start..<start + size].joined(separator: " "))
                if let hit = placeIndex[key] { return (hit, "") }
            }
        }
        return ("", words.prefix(4).joined(separator: " "))
    }

    // MARK: the whole page

    /// `rows` read right to left (Arabic), `ltrRows` the same rows left to right (MRZ and English).
    static func parse(_ rows: [String], ltrRows: [String]? = nil) -> PassportScan {
        let ltr = (ltrRows ?? rows)
        var r = parseTD3(ltr) ?? parseTD3(rows) ?? PassportScan()
        let lines = rows.map(CardParser.cleanLine).filter { !$0.isEmpty }
        let ltrLines = ltr.map(CardParser.cleanLine).filter { !$0.isEmpty }

        // printed dates with their labels (used when the lower lines were not read)
        var labelled: [String] = []
        for group in [ltrLines, lines] {
            for (i, row) in group.enumerated() {
                if r.birthDate == nil, isBirthRow(row) { r.birthDate = dates(row).first ?? (i + 1 < group.count ? dates(group[i + 1]).first : nil) }
                if r.expiryDate == nil, isExpiryRow(row), !isIssueDateRow(row) {
                    r.expiryDate = dates(row).first ?? (i + 1 < group.count ? dates(group[i + 1]).first : nil)
                }
                if isIssueDateRow(row) {
                    labelled += dates(row)
                    if i + 1 < group.count { labelled += dates(group[i + 1]) }
                    if i + 2 < group.count, dates(group[i + 1]).isEmpty { labelled += dates(group[i + 2]) }
                }
                if r.issuePlace.isEmpty, isPlaceRow(row) {
                    var found = place(row)
                    if found.matched.isEmpty, found.read.isEmpty, i + 1 < group.count { found = place(group[i + 1]) }
                    r.issuePlace = found.matched
                    if found.matched.isEmpty, r.issuePlaceRead.isEmpty { r.issuePlaceRead = found.read }
                }
            }
        }

        // issue date: the labelled date that is neither the birth date nor the expiry date, earliest first
        let known = Set([r.birthDate, r.expiryDate].compactMap { $0 })
        let today = Day.todayISO
        if let pick = labelled.filter({ !known.contains($0) && $0 <= today }).sorted().first {
            r.issueDate = pick
        } else {
            // no label read: a date between birth and expiry, best one 5 or 10 years before expiry
            let all = (lines + ltrLines).flatMap { dates($0) }
            var candidates = Array(Set(all)).filter { !known.contains($0) && $0 <= today }
            if let birth = r.birthDate { candidates = candidates.filter { $0 > birth } }
            if let expiry = r.expiryDate { candidates = candidates.filter { $0 < expiry } }
            if let expiry = r.expiryDate, let end = Day.date(expiry) {
                func gap(_ iso: String) -> Int {
                    guard let d = Day.date(iso) else { return 9999 }
                    return [5, 10].map { years -> Int in
                        let start = Calendar(identifier: .gregorian).date(byAdding: .year, value: -years, to: end) ?? end
                        return abs(Calendar(identifier: .gregorian).dateComponents([.day], from: start, to: d).day ?? 9999)
                    }.min() ?? 9999
                }
                if let best = candidates.min(by: { gap($0) < gap($1) }), gap(best) <= 3 {
                    r.issueDate = best
                } else if let latest = candidates.max() {
                    r.issueDate = latest
                }
            } else if candidates.count == 1 {
                r.issueDate = candidates[0]
            }
            if r.issueDate != nil { r.notes.append("تاريخ الإصدار مستنتج من التواريخ في الصفحة: راجعه") }
        }

        if !r.fromMRZ {
            if r.number.isEmpty {  // printed «Passport No» row
                for row in ltrLines + lines {
                    let upper = row.uppercased()
                    let n = Rules.normalize(row)
                    guard upper.contains("PASSPORT NO") || upper.contains("PASSPORT NUMBER") || n.contains("رقمالجواز") else { continue }
                    if let value = CardParser.firstMatch("([A-Z]{0,2}[0-9]{6,9}[A-Z]?)", in: upper.replacingOccurrences(of: " ", with: ""), group: 1) {
                        r.number = value
                        break
                    }
                }
            }
            if !r.isEmpty { r.notes.append(PassportScan.noMRZNote) }
        }
        if r.issueDate == nil && !r.isEmpty {
            r.notes.append(PassportScan.noIssueDateNote)
        }
        return r
    }
}

extension Doc {
    /// Fills the passport fields that were read; fields that were not read keep their value.
    mutating func apply(_ p: PassportScan) {
        if !p.number.isEmpty { number = p.number }
        if let issue = p.issueDate { issueDate = issue }
        if let expiry = p.expiryDate {
            expiryDate = expiry
            status = Rules.liveStatus(expiry: expiry, current: status.isEmpty ? "ساري" : status)
        }
        if !p.issuingCountry.isEmpty { issuingCountry = p.issuingCountry }
        if !p.issuePlace.isEmpty { issuePlace = p.issuePlace }
    }
}
