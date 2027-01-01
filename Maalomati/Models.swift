import Foundation

// MARK: dates (ISO "YYYY-MM-DD" strings, as stored by the Python app)

enum Day {
    static var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }()

    static let isoFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func date(_ iso: String?) -> Date? {
        guard let iso, iso.count >= 10 else { return nil }
        return isoFormatter.date(from: String(iso.prefix(10)))
    }

    static func iso(_ date: Date?) -> String? {
        guard let date else { return nil }
        return isoFormatter.string(from: date)
    }

    /// How a date is written on the built-in screens and in messages: $1 year, $2 month, $3 day. Saved values stay ISO.
    static let look = "$1-$2-$3"

    /// Every date inside a text in that form, with the marks that keep its order after an Arabic word
    /// (without them 2027-01-30 shows as 30-01-2027).
    static func marked(_ text: String) -> String {
        text.replacingOccurrences(of: "(?<![A-Za-z0-9_./-])([0-9]{4})-([0-9]{2})-([0-9]{2})(?![A-Za-z0-9_/-])",
                                  with: "\u{200E}\(look)\u{200F}", options: .regularExpression)
    }

    static var todayISO: String { isoFormatter.string(from: Date()) }

    /// Days from today to the date (negative when it has passed).
    static func until(_ iso: String?) -> Int? {
        guard let target = date(iso), let today = date(todayISO) else { return nil }
        return calendar.dateComponents([.day], from: today, to: target).day
    }

    /// UTC timestamp for created_at / updated_at (datetime.utcnow() in the Python app).
    static func utcStamp() -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSSSS"
        return formatter.string(from: Date())
    }
}

// MARK: documents

enum DocKind: String, CaseIterable, Identifiable, Hashable {
    case civilCard = "civil_card"
    case passport
    case drivingLicense = "driving_license"

    var id: String { rawValue }

    var table: String {
        switch self {
        case .civilCard: return "civil_cards"
        case .passport: return "passports"
        case .drivingLicense: return "driving_licenses"
        }
    }

    var numberColumn: String {
        switch self {
        case .civilCard: return "card_number"
        case .passport: return "passport_number"
        case .drivingLicense: return "license_number"
        }
    }

    var title: String {
        switch self {
        case .civilCard: return "البطاقة المدنية"
        case .passport: return "جواز السفر"
        case .drivingLicense: return "رخصة القيادة"
        }
    }

    var listTitle: String {
        switch self {
        case .civilCard: return "البطاقات المدنية"
        case .passport: return "الجوازات"
        case .drivingLicense: return "رخص القيادة"
        }
    }

    var numberLabel: String {
        switch self {
        case .civilCard: return "الرقم المسلسل"
        case .passport: return "رقم الجواز"
        case .drivingLicense: return "رقم الرخصة"
        }
    }

    var icon: String {
        switch self {
        case .civilCard: return "person.text.rectangle"
        case .passport: return "book.closed"
        case .drivingLicense: return "car.side"
        }
    }

    var searchHint: String {
        switch self {
        case .civilCard: return "بحث بالاسم أو الرقم المدني…"
        case .passport: return "بحث بالاسم أو رقم الجواز…"
        case .drivingLicense: return "بحث بالاسم أو رقم الرخصة…"
        }
    }

    /// Columns of this document's table, besides id and person_id.
    var columns: [String] {
        switch self {
        case .civilCard: return ["card_number", "issue_date", "expiry_date", "issuing_authority", "status"]
        case .passport: return ["passport_number", "issue_date", "expiry_date", "issuing_country", "issue_place", "status"]
        case .drivingLicense: return ["license_number", "license_type", "issue_date", "expiry_date", "issuing_authority", "status"]
        }
    }
}

struct Doc: Equatable {
    var id: Int?
    var number = ""
    var issueDate: String?
    var expiryDate: String?
    var issuingAuthority = ""
    var issuingCountry = ""
    var issuePlace = ""
    var licenseType = ""
    var status = ""

    var isRecorded: Bool { !number.isEmpty || expiryDate != nil }
}

struct Person: Identifiable, Equatable {
    var id: Int = 0
    var civilId = ""
    var firstName = ""
    var secondName = ""
    var thirdName = ""
    var lastName = ""
    var fullName = ""
    var nationality = ""
    var sponsor = ""  // اسم الكفيل (non-Kuwaitis)
    var occupation = ""  // المهنة، من ظهر البطاقة المدنية
    var gender = ""
    var birthDate: String?
    var phone = ""
    var email = ""
    var address = ""
    var governorate = ""
    var area = ""
    var block = ""
    var street = ""
    var avenue = ""
    var plot = ""
    var floor = ""
    var unit = ""
    var paci = ""
    var bloodType = ""
    var housingType = ""
    var notes = ""
    var civilCard = Doc()
    var passport = Doc()
    var drivingLicense = Doc()

    func doc(_ kind: DocKind) -> Doc {
        switch kind {
        case .civilCard: return civilCard
        case .passport: return passport
        case .drivingLicense: return drivingLicense
        }
    }
}

struct VehicleLicense: Equatable {
    var id: Int?
    var number = ""
    var issueDate: String?
    var expiryDate: String?
    var registrationType = ""
    var issuingAuthority = ""
    var status = ""
}

struct Vehicle: Identifiable, Equatable {
    var id: Int = 0
    var ownerId: Int = 0
    var plate = ""
    var make = ""
    var model = ""
    var year = ""
    var color = ""
    var chassis = ""
    var engine = ""
    var insuranceExpiry: String?
    var notes = ""
    var license = VehicleLicense()
}

struct Role: Identifiable, Equatable, Hashable {
    var id: Int = 0
    var name = ""
    var description = ""
    var permissions: [String] = []
    var isSystem = false
    var usersCount = 0
}

struct AppUser: Identifiable, Equatable, Hashable {
    var id: Int = 0
    var username = ""
    var fullName = ""
    var email = ""
    var roleId: Int = 0
    var roleName = ""
    var isActive = true
    var permissions: [String] = []
}

struct Snapshot {
    var persons: [Person] = []
    var vehicles: [Vehicle] = []

    func person(_ id: Int) -> Person? { persons.first { $0.id == id } }
    func vehicle(_ id: Int) -> Vehicle? { vehicles.first { $0.id == id } }
    func vehicles(of personId: Int) -> [Vehicle] { vehicles.filter { $0.ownerId == personId } }
}

struct ExpiringItem: Identifiable {
    enum Entity: String { case civilCard = "civil_card", passport, drivingLicense = "driving_license", vehicleLicense = "vehicle_license" }
    var entity: Entity
    var entityId: Int
    var ownerName: String
    var ownerPhone: String
    var documentName: String
    var documentNumber: String
    var expiryDate: String
    var daysRemaining: Int?

    var id: String { "\(entity.rawValue)-\(entityId)" }

    var icon: String {
        switch entity {
        case .civilCard: return DocKind.civilCard.icon
        case .passport: return DocKind.passport.icon
        case .drivingLicense: return DocKind.drivingLicense.icon
        case .vehicleLicense: return "car.fill"
        }
    }
}

// MARK: shared rules (ported from the Python services and constants)

enum Rules {
    static let closedStatuses = ["مفقود", "ملغي"]

    /// _document_status_from_expiry
    static func status(expiry: String?, current: String) -> String {
        let status = current.trimmingCharacters(in: .whitespaces)
        if closedStatuses.contains(status) { return status }
        guard let expiry else { return status.isEmpty ? "ساري" : status }
        return expiry < Day.todayISO ? "منتهي" : "ساري"
    }

    /// status_for (used live in the forms)
    static func liveStatus(expiry: String?, current: String) -> String {
        if closedStatuses.contains(current) || expiry == nil { return current }
        return expiry! < Day.todayISO ? "منتهي" : "ساري"
    }

    static func fullName(explicit: String, parts: [String]) -> String {
        let trimmed = explicit.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { return trimmed }
        return parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// compose_address
    static func composeAddress(area: String, block: String, street: String, avenue: String, plot: String,
                               floor: String, unit: String, housing: String, paci: String) -> String {
        func t(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
        var pieces: [String] = []
        if !t(area).isEmpty { pieces.append(t(area)) }
        for (value, label) in [(block, "قطعة"), (street, "شارع"), (avenue, "جادة"), (plot, "قسيمة"), (floor, "الدور"), (unit, "وحدة")] {
            let item = t(value)
            if !item.isEmpty { pieces.append(item.hasPrefix(label) ? item : "\(label) \(item)") }
        }
        var text = pieces.joined(separator: "، ")
        if !t(housing).isEmpty { text = (text.isEmpty ? "" : text + " - ") + t(housing) }
        if !t(paci).isEmpty { text = (text.isEmpty ? "" : text + " - ") + "الرقم الآلي " + t(paci) }
        return text
    }

    /// normalize_lookup_text
    static func normalize(_ text: String) -> String {
        let map: [Character: String] = ["أ": "ا", "إ": "ا", "آ": "ا", "ٱ": "ا", "ة": "ه", "ى": "ي", "ؤ": "و", "ئ": "ي", "ـ": ""]
        var out = ""
        for ch in text.trimmingCharacters(in: .whitespaces).lowercased() {
            let mapped = map[ch] ?? String(ch)
            for c in mapped where c.isLetter || c.isNumber { out.append(c) }
        }
        return out
    }

    /// Non-Kuwaitis carry a sponsor's name. An empty nationality is treated as not yet known (field hidden).
    static func needsSponsor(_ nationality: String) -> Bool {
        let key = normalize(nationality)
        return !key.isEmpty && !key.hasPrefix("كويت") && key != "الكويت"
    }

    static func isKuwaiti(_ nationality: String) -> Bool {
        let key = normalize(nationality)
        return key.hasPrefix("كويت") || key == "الكويت"
    }

    /// The sponsor is shown for non-Kuwaitis, and also when one was read from the card before the nationality was known.
    static func showsSponsor(_ nationality: String, _ sponsor: String) -> Bool {
        !isKuwaiti(nationality) && (needsSponsor(nationality) || !sponsor.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    static func matches(_ term: String, _ values: String...) -> Bool {
        let t = term.trimmingCharacters(in: .whitespaces).lowercased()
        if t.isEmpty { return true }
        return values.contains { $0.lowercased().contains(t) }
    }

    static func phoneDigits(_ phone: String) -> String {
        var digits = phone.filter { $0.isASCII && $0.isNumber }
        if digits.hasPrefix("00") { digits.removeFirst(2) }
        if digits.count == 8 { digits = "965" + digits }
        return digits
    }

    static func initials(_ name: String) -> String {
        let words = name.split(separator: " ").map(String.init)
        guard let first = words.first, let firstChar = first.first else { return "؟" }
        var last = words.count > 1 ? words.last! : ""
        if last.hasPrefix("ال") && last.count > 3 { last = String(last.dropFirst(2)) }
        return String(firstChar) + (last.first.map { String($0) } ?? "")
    }

    static func merge(_ lists: [String]...) -> [String] {
        var out: [String] = []
        var seen = Set<String>()
        for list in lists {
            for value in list {
                let text = value.trimmingCharacters(in: .whitespaces)
                if !text.isEmpty && !seen.contains(text) {
                    out.append(text)
                    seen.insert(text)
                }
            }
        }
        return out
    }

    static func daysText(_ days: Int?) -> String {
        guard let days else { return "" }
        if days < 0 { return "منتهي منذ \(-days) يوم" }
        if days == 0 { return "ينتهي اليوم" }
        return "باقي \(days) يوم"
    }

    static func shortDays(_ days: Int?) -> String {
        guard let days else { return "" }
        if days < 0 { return "منتهي" }
        if days == 0 { return "اليوم" }
        return days <= 10 ? "\(days) أيام" : "\(days) يوم"
    }

    /// _format_days_remaining (WhatsApp message)
    static func remainingText(_ days: Int?) -> String {
        guard let days else { return "" }
        if days < 0 {
            let d = -days
            if d == 1 { return "منتهي منذ يوم واحد" }
            if d == 2 { return "منتهي منذ يومين" }
            if (3...10).contains(d) { return "منتهي منذ \(d) أيام" }
            return "منتهي منذ \(d) يوم"
        }
        if days == 0 { return "ينتهي اليوم" }
        if days == 1 { return "بعد يوم واحد" }
        if days == 2 { return "بعد يومين" }
        if (3...10).contains(days) { return "بعد \(days) أيام" }
        return "بعد \(days) يوم"
    }

    /// _render_whatsapp_item_body
    static func whatsappBody(_ item: ExpiringItem) -> String {
        let number = item.documentNumber.isEmpty ? "-" : item.documentNumber
        return [
            "تنبيه انتهاء - \(item.documentName)",
            "",
            "صاحب المستند: \(item.ownerName.isEmpty ? "-" : item.ownerName)",
            "نوع المستند: \(item.documentName)",
            "رقم المستند: \(number)",
            Day.marked("تاريخ الانتهاء: \(item.expiryDate)"),
            "الحالة: \(remainingText(item.daysRemaining))",
            "",
            "يرجى مراجعة المستند واتخاذ الإجراء اللازم.",
        ].joined(separator: "\n")
    }
}

// MARK: vehicle catalogue and Kuwait areas

struct CatalogMake: Decodable {
    let name: String
    let aliases: [String]?
    let models: [String]?
}

enum Catalog {
    static let makes: [CatalogMake] = {
        struct File: Decodable { let makes: [CatalogMake] }
        guard let url = Bundle.main.url(forResource: "vehicle_catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else { return [] }
        return file.makes
    }()

    static var makeNames: [String] { makes.map(\.name) }

    private static let makeIndex: [String: String] = {
        var index: [String: String] = [:]
        for item in makes {
            for key in [item.name] + (item.aliases ?? []) {
                let k = Rules.normalize(key)
                if index[k] == nil { index[k] = item.name }
            }
        }
        return index
    }()

    static func resolveMake(_ text: String) -> String { makeIndex[Rules.normalize(text)] ?? "" }

    static func models(for make: String) -> [String] {
        let name = resolveMake(make)
        return makes.first { $0.name == name }?.models ?? []
    }

    private static func areaKey(_ text: String) -> String {
        var key = Rules.normalize(text)
        for prefix in ["ضاحيه", "مدينه"] where key.hasPrefix(prefix) && key.count > prefix.count + 2 {
            key = String(key.dropFirst(prefix.count))
        }
        return key
    }

    private static let areaIndex: [String: (String, String)] = {
        var index: [String: (String, String)] = [:]
        for (gov, areas) in Lists.areasByGovernorate {
            for area in areas where index[areaKey(area)] == nil { index[areaKey(area)] = (area, gov) }
        }
        for (alias, area) in Lists.areaAliases {
            if index[areaKey(alias)] == nil, let target = index[areaKey(area)] { index[areaKey(alias)] = target }
        }
        return index
    }()

    /// (area, governorate) for an area typed with any common spelling, or ("", "").
    static func resolveArea(_ text: String) -> (String, String) { areaIndex[areaKey(text)] ?? ("", "") }
}
