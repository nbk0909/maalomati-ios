import PhotosUI
import SwiftUI
import UIKit
import Vision
import VisionKit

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
    var face: UIImage?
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
        if face == nil { face = other.face }
        notes += other.notes
    }

    var summary: [(String, String)] {
        [("الرقم المدني", civilId), ("الرقم المسلسل", cardNumber), ("الاسم", fullName), ("الاسم بالإنجليزي", nameEnglish),
         ("الجنسية", nationality), ("الجنس", gender), ("تاريخ الميلاد", birthDate ?? ""), ("انتهاء البطاقة", expiryDate ?? ""),
         ("فصيلة الدم", bloodType), ("المنطقة", area), ("القطعة", block), ("الشارع", street), ("القسيمة", plot), ("الرقم الآلي", paci)]
            .filter { !$0.1.isEmpty }
    }
}

// MARK: reading the text

enum CardReader {
    /// Rows of text, top to bottom; pieces on the same line are joined right to left.
    static func recognize(_ image: UIImage) async -> [String] {
        guard let cgImage = image.cgImage else { return [] }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = false
                let wanted = ["ar-SA", "en-US"]
                let supported = (try? request.supportedRecognitionLanguages()) ?? ["en-US"]
                request.recognitionLanguages = wanted.filter { supported.contains($0) }
                let handler = VNImageRequestHandler(cgImage: cgImage, orientation: image.cgOrientation)
                try? handler.perform([request])
                let items: [(String, CGRect)] = (request.results ?? []).compactMap { obs in
                    guard let text = obs.topCandidates(1).first?.string else { return nil }
                    return (text, obs.boundingBox)
                }
                continuation.resume(returning: groupRows(items))
            }
        }
    }

    static func groupRows(_ items: [(String, CGRect)]) -> [String] {
        var rows: [[(String, CGRect)]] = []
        for item in items.sorted(by: { $0.1.midY > $1.1.midY }) {
            if let index = rows.firstIndex(where: { row in
                let ref = row[0].1
                return abs(ref.midY - item.1.midY) < max(ref.height, item.1.height) * 0.55
            }) {
                rows[index].append(item)
            } else {
                rows.append([item])
            }
        }
        return rows.map { row in
            row.sorted { $0.1.minX > $1.1.minX }.map(\.0).joined(separator: " ")
        }
    }

    static func face(in image: UIImage) async -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNDetectFaceRectanglesRequest()
                let handler = VNImageRequestHandler(cgImage: cgImage, orientation: image.cgOrientation)
                try? handler.perform([request])
                guard let face = (request.results ?? []).max(by: { $0.boundingBox.width < $1.boundingBox.width }) else {
                    continuation.resume(returning: nil)
                    return
                }
                let upright = image.uprightCGImage() ?? cgImage
                let w = CGFloat(upright.width), h = CGFloat(upright.height)
                let box = face.boundingBox
                let faceRect = CGRect(x: box.minX * w, y: (1 - box.maxY) * h, width: box.width * w, height: box.height * h)
                let cropW = faceRect.width * 1.9
                let cropH = cropW * 4 / 3
                var crop = CGRect(x: faceRect.midX - cropW / 2, y: faceRect.midY - cropH * 0.45, width: cropW, height: cropH)
                crop = crop.intersection(CGRect(x: 0, y: 0, width: w, height: h))
                guard !crop.isNull, let cut = upright.cropping(to: crop) else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: UIImage(cgImage: cut))
            }
        }
    }

    static func read(_ image: UIImage) async -> ScanResult {
        let rows = await recognize(image)
        var result = CardParser.parse(rows)
        if !result.civilId.isEmpty || !result.fullName.isEmpty, let face = await face(in: image) {
            result.face = face
        }
        return result
    }
}

extension UIImage {
    var cgOrientation: CGImagePropertyOrientation {
        switch imageOrientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }

    func uprightCGImage() -> CGImage? {
        if imageOrientation == .up { return cgImage }
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in draw(in: CGRect(origin: .zero, size: size)) }.cgImage
    }
}

// MARK: parsing (ported from the Python app's mobile/scan.py, simplified)

enum CardParser {
    static let iso3: [String: String] = [
        "KWT": "كويتي", "SAU": "سعودي", "BHR": "بحريني", "QAT": "قطري", "ARE": "إماراتي", "OMN": "عماني", "IRQ": "عراقي",
        "JOR": "أردني", "SYR": "سوري", "LBN": "لبناني", "PSE": "فلسطيني", "EGY": "مصري", "SDN": "سوداني", "YEM": "يمني",
        "TUN": "تونسي", "DZA": "جزائري", "MAR": "مغربي", "LBY": "ليبي", "IND": "هندي", "PAK": "باكستاني", "BGD": "بنغالي",
        "PHL": "فلبيني", "NPL": "نيبالي", "LKA": "سريلانكي", "IRN": "إيراني", "TUR": "تركي", "USA": "أمريكي", "GBR": "بريطاني",
        "CAN": "كندي", "AFG": "أفغاني", "ETH": "إثيوبي", "IDN": "إندونيسي", "KEN": "كيني", "CHN": "صيني", "FRA": "فرنسي",
        "DEU": "ألماني", "AUS": "أسترالي", "GHA": "غاني", "NGA": "نيجيري", "UGA": "أوغندي", "VNM": "فيتنامي", "THA": "تايلاندي",
        "RUS": "روسي", "UKR": "أوكراني", "BDN": "غير محدد الجنسية", "XXA": "غير محدد الجنسية",
    ]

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
        return String(text.map { map[$0] ?? $0 })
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

    static func nationality(from words: [String], latin: String) -> String {
        let index = Dictionary(Lists.nationalities.map { (Rules.normalize($0), $0) }, uniquingKeysWith: { a, _ in a })
        for word in words { if let hit = index[Rules.normalize(word)] { return hit } }
        let english: [String: String] = ["KUWAIT": "KWT", "SAUDI": "SAU", "EGYPT": "EGY", "INDIA": "IND", "PAKISTAN": "PAK",
                                         "BANGLADESH": "BGD", "PHILIPPINE": "PHL", "FILIPINO": "PHL", "NEPAL": "NPL", "SRI": "LKA",
                                         "IRAN": "IRN", "SYRIA": "SYR", "JORDAN": "JOR", "LEBAN": "LBN", "IRAQ": "IRQ"]
        let upper = latin.uppercased()
        for (word, code) in english where upper.contains(word) { return iso3[code] ?? "" }
        return ""
    }

    static func parse(_ raw: [String]) -> ScanResult {
        let rows = raw.map(cleanLine).filter { !$0.isEmpty }
        var r = parseTD1(raw) ?? ScanResult()
        let all = rows.joined(separator: " ")

        for row in rows {
            let n = normAr(row)
            let upper = row.uppercased()
            // civil ID
            if r.civilId.isEmpty, n.contains("المدني") || upper.contains("CIVIL") {
                if let id = firstMatch("(?<!\\d)([1-3]\\d{11})(?!\\d)", in: row.replacingOccurrences(of: " ", with: "")) { r.civilId = id }
            }
            if n.contains("الميلاد") || upper.contains("BIRTH"), r.birthDate == nil { r.birthDate = dates(row).first }
            if n.contains("الانتهاء") || upper.contains("EXPIR"), r.expiryDate == nil { r.expiryDate = dates(row).first }
            if n.contains("الجنسيه") || upper.contains("NATIONAL"), r.nationality.isEmpty {
                r.nationality = nationality(from: arabicWords(row).filter { !labelWords.contains(normAr($0)) }, latin: upper.replacingOccurrences(of: "NATIONALITY", with: ""))
            }
            if r.gender.isEmpty {
                let words = Set(arabicWords(row).map(normAr))
                if !words.isDisjoint(with: ["انثي", "انتي", "انثا"]) { r.gender = "أنثى" }
                else if !words.isDisjoint(with: ["ذكر", "دكر", "زكر"]) { r.gender = "ذكر" }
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

// MARK: screen

struct DocumentCamera: UIViewControllerRepresentable {
    let onDone: ([UIImage]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onDone: ([UIImage]) -> Void
        init(onDone: @escaping ([UIImage]) -> Void) { self.onDone = onDone }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            onDone((0..<scan.pageCount).map { scan.imageOfPage(at: $0) })
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { onDone([]) }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { onDone([]) }
    }
}

struct CardScannerView: View {
    let onApply: (ScanResult) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showCamera = false
    @State private var items: [PhotosPickerItem] = []
    @State private var reading = false
    @State private var result: ScanResult?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    CardBox(padding: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("قراءة البطاقة المدنية", systemImage: "camera.viewfinder").font(.headline).foregroundStyle(Theme.accentText)
                            Text("صوّر الوجه الأمامي ثم الخلفي في نفس المرة. القراءة تتم على الجهاز فقط، ولا يُحفظ شيء حتى تراجع البيانات وتضغط حفظ.")
                                .font(.system(size: 13)).foregroundStyle(Theme.muted)
                            if VNDocumentCameraViewController.isSupported {
                                BigButton(title: "فتح الكاميرا", icon: "camera") { showCamera = true }
                            }
                            PhotosPicker(selection: $items, maxSelectionCount: 2, matching: .images) {
                                Label("اختيار صور من الألبوم", systemImage: "photo.on.rectangle")
                                    .font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity).padding(12)
                                    .background(Theme.glass).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }
                    }
                    if reading {
                        HStack { ProgressView().tint(Theme.accentText); Text("جارٍ القراءة…").foregroundStyle(Theme.muted) }
                    }
                    if let result {
                        if result.summary.isEmpty {
                            Text("ما قدرت أقرأ بيانات من الصورة. جرّب صورة أوضح بإضاءة أفضل.").foregroundStyle(Theme.warning)
                        } else {
                            if let face = result.face {
                                Image(uiImage: face).resizable().scaledToFit().frame(height: 120)
                                    .clipShape(RoundedRectangle(cornerRadius: 12)).frame(maxWidth: .infinity)
                            }
                            InfoSection(title: "ما تمت قراءته", icon: "text.viewfinder", rows: result.summary.map { ($0.0, $0.1, nil) })
                            ForEach(result.notes, id: \.self) { note in
                                Label(note, systemImage: "exclamationmark.triangle").font(.system(size: 13)).foregroundStyle(Theme.warning)
                            }
                            BigButton(title: "تعبئة النموذج", icon: "square.and.arrow.down") {
                                onApply(result)
                                dismiss()
                            }
                        }
                    }
                }
                .padding()
            }
            .screenBackground()
            .navigationTitle("قراءة البطاقة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .fullScreenCover(isPresented: $showCamera) {
                DocumentCamera { images in
                    showCamera = false
                    read(images)
                }
                .ignoresSafeArea()
            }
            .onChange(of: items) { picked in
                guard !picked.isEmpty else { return }
                Task {
                    var images: [UIImage] = []
                    for item in picked {
                        if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { images.append(image) }
                    }
                    items = []
                    read(images)
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }

    private func read(_ images: [UIImage]) {
        guard !images.isEmpty else { return }
        reading = true
        result = nil
        Task {
            var merged = ScanResult()
            for image in images { merged.merge(await CardReader.read(image)) }
            result = merged
            reading = false
        }
    }
}
