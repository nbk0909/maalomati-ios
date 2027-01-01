// Checks that the civil-card reader fills nationality, gender and sponsor from sample OCR rows.
// Built on the CI runner with: swiftc Maalomati/Models.swift Maalomati/Lists.swift Maalomati/CardText.swift Tests/parser/main.swift
import Foundation

var failures = 0
func expect(_ name: String, _ rows: [String], nationality: String? = nil, gender: String? = nil, sponsor: String? = nil,
            occupation: String? = nil, fields: [(String, String)] = []) {
    let r = CardParser.parse(rows)
    var problems: [String] = []
    if let nationality, r.nationality != nationality { problems.append("nationality «\(r.nationality)» != «\(nationality)»") }
    if let gender, r.gender != gender { problems.append("gender «\(r.gender)» != «\(gender)»") }
    if let sponsor, r.sponsor != sponsor { problems.append("sponsor «\(r.sponsor)» != «\(sponsor)»") }
    if let occupation, r.occupation != occupation { problems.append("occupation «\(r.occupation)» != «\(occupation)»") }
    let got = Dictionary(r.summary, uniquingKeysWith: { a, _ in a })
    for (key, want) in fields where got[key, default: ""] != want { problems.append("\(key) «\(got[key, default: ""])» != «\(want)»") }
    if problems.isEmpty {
        print("ok   \(name)")
    } else {
        failures += 1
        print("FAIL \(name): " + problems.joined(separator: ", "))
        print("     rows: \(rows)")
    }
}

// Sri Lankan front: English code and Arabic country on the labelled rows
expect("Sri Lanka, code + country", [
    "STATE OF KUWAIT دولة الكويت",
    "Civil ID No 285010100001 الرقم المدني",
    "Name نموذج تجريبي الاسم",
    "Nationality LKA الجنسية سريلانكا",
    "Sex F الجنس أنثى",
    "Birth Date 01/01/1985 تاريخ الميلاد",
], nationality: "سريلانكي", gender: "أنثى")

expect("Sri Lanka, code only", [
    "Civil ID No 285010100001",
    "Nationality LKA",
    "Sex F",
], nationality: "سريلانكي", gender: "أنثى")

expect("Sri Lanka, value on the next row", [
    "Civil ID No 285010100001 الرقم المدني",
    "Nationality الجنسية",
    "SRI LANKA",
    "Sex الجنس",
    "F",
], nationality: "سريلانكي", gender: "أنثى")

expect("Sri Lanka, «سيلانية» spelling", [
    "الجنسية سيلانية",
    "الجنس انثى",
], nationality: "سريلانكي", gender: "أنثى")

expect("Code without any label", [
    "285010100001",
    "LKA",
    "01/01/1985",
], nationality: "سريلانكي")

expect("India, Arabic feminine form", [
    "الجنسية هندية",
    "Sex M الجنس ذكر",
], nationality: "هندي", gender: "ذكر")

expect("Sponsor row", [
    "Nationality IND الجنسية الهند",
    "Sponsor الكفيل شركة النور للتجارة",
], nationality: "هندي", sponsor: "شركة النور للتجارة")

expect("Kuwaiti male (unchanged)", [
    "Civil ID No 289010112345 الرقم المدني",
    "Nationality KWT الجنسية كويتي",
    "Sex M الجنس ذكر",
], nationality: "كويتي", gender: "ذكر")

expect("Month name is not a nationality", [
    "Expiry 12 MAR 2027",
], nationality: "")

// Back of a non-Kuwaiti civil card, laid out like a real one (made-up values), employer line under the occupation
let back = [
    "الرقم المدني: 290010100002 فصيلة الدم:",
    "المهنة: مساح ارضيات / مباني 18",
    "شركه المثال للمقاولات العامه للمباني",
    "العنـــــوان: الفروانيه القطعة:3",
    "قسيمة: 52 الوحدة:شقه الرقم:11",
    "الـــــدور: 2 الرقم الآلي: 10000001",
    "المسلسل: Serial No:",
]
expect("Card back: occupation, employer, address", back,
       sponsor: "شركه المثال للمقاولات العامه للمباني", occupation: "مساح ارضيات / مباني",
       fields: [("الرقم المدني", "290010100002"), ("المنطقة", "الفروانية"), ("القطعة", "3"), ("القسيمة", "52"),
                ("الدور", "2"), ("الوحدة", "11"), ("نوع السكن", "شقة"), ("الرقم الآلي", "10000001"), ("فصيلة الدم", "")])

// Same card read with the number in front of the occupation and the value on its own row
expect("Card back: occupation value on the next row", [
    "الرقم المدني: 290010100002",
    "18 المهنة:",
    "مساح ارضيات / مباني",
    "شركه المثال للمقاولات العامه للمباني",
    "العنوان: الفروانيه القطعة:3",
], sponsor: "شركه المثال للمقاولات العامه للمباني", occupation: "مساح ارضيات / مباني")

// Front then back, merged as the app does when both sides are scanned
do {
    var front = CardParser.parse(["Civil ID No 285010100001", "Nationality LKA الجنسية سريلانكا", "Sex F الجنس أنثى"])
    front.merge(CardParser.parse(back))
    let ok = front.nationality == "سريلانكي" && front.gender == "أنثى" && front.occupation == "مساح ارضيات / مباني"
        && front.sponsor == "شركه المثال للمقاولات العامه للمباني" && front.civilId == "285010100001"
    print(ok ? "ok   Front + back merged" : "FAIL Front + back merged: \(front.summary)")
    if !ok { failures += 1 }
}


// MARK: passport data page (made-up passport, check digits computed for it)

let mrz1 = "P<KWTALMITHALI<<NAMOUDHAJ<TAJRIBI<<<<<<<<<<<"
let mrz2 = "X123456707KWT8501019M3002142<<<<<<<<<<<<<<08"

func expectPassport(_ name: String, _ rows: [String], ltr: [String]? = nil, _ want: [String: String], card: Bool = false) {
    let p: PassportScan
    if card {
        p = CardParser.parse(rows).passport ?? PassportScan()
    } else {
        p = PassportParser.parse(rows, ltrRows: ltr)
    }
    let got: [String: String] = [
        "number": p.number, "nationality": p.nationality, "country": p.issuingCountry, "gender": p.gender,
        "birth": p.birthDate ?? "", "expiry": p.expiryDate ?? "", "issue": p.issueDate ?? "", "place": p.issuePlace, "name": p.nameEnglish,
    ]
    let problems = want.compactMap { key, value in got[key] == value ? nil : "\(key) «\(got[key] ?? "")» != «\(value)»" }
    if problems.isEmpty {
        print("ok   \(name)")
    } else {
        failures += 1
        print("FAIL \(name): " + problems.sorted().joined(separator: ", ") + " notes: \(p.notes)")
    }
}

let fullPassport = ["number": "X12345670", "nationality": "كويتي", "country": "الكويت", "gender": "ذكر",
                    "birth": "1985-01-01", "expiry": "2030-02-14", "name": "NAMOUDHAJ TAJRIBI ALMITHALI"]

expectPassport("Passport: lower lines + «Date of issue 15 FEB 2020»", [
    "STATE OF KUWAIT PASSPORT",
    "Date of birth 01/01/1985",
    "Date of issue 15 FEB 2020",
    "Date of expiry 14 FEB 2030",
    "Place of issue KUWAIT",
    mrz1, mrz2,
], fullPassport.merging(["issue": "2020-02-15", "place": "الكويت"]) { _, b in b })

expectPassport("Passport: Arabic label «تاريخ الإصدار»", [
    "تاريخ الإصدار 15/02/2020",
    "تاريخ الانتهاء 14/02/2030",
    "مكان الإصدار الكويت",
    mrz1, mrz2,
], ["issue": "2020-02-15", "expiry": "2030-02-14", "place": "الكويت"])

expectPassport("Passport: label row then two dates under it", [
    "Date of issue Date of expiry",
    "15 FEB 2020 14 FEB 2030",
    mrz1, mrz2,
], ["issue": "2020-02-15", "expiry": "2030-02-14"])

expectPassport("Passport: value under its own label", [
    "Date of issue / تاريخ الإصدار",
    "15.02.2020",
    mrz1, mrz2,
], ["issue": "2020-02-15"])

expectPassport("Passport: no label read, issue date 10 years before expiry", [
    "01/01/1985", "15/02/2020", "14/02/2030",
    mrz1, mrz2,
], ["issue": "2020-02-15"])

expectPassport("Passport: lower lines read with spaces and « marks, O for 0", [
    "P«KWTALMITHALI«« NAMOUDHAJ«TAJRIBI «««««««««««",
    "X1234567O7KWT 8501019M3002142 «««««««««««««« 08",
    "Date of Issue 15 FEB /FEV 20",
], fullPassport.merging(["issue": "2020-02-15"]) { _, b in b })

expectPassport("Passport: short page", [
    "Date of issue 15 FEB 2020", mrz1, mrz2,
], ["number": "X12345670", "issue": "2020-02-15"])

do {  // a civil card is not taken for a passport
    let card = PassportParser.parseTD3(["IDKWT123456789<285010100001<<", "8501011M3002142LKA<<<<<<<<<<<6", "TAJRIBI<<NAMOUDHAJ<<<<<<<<<<<<"])
    print(card == nil ? "ok   Civil card lower lines are not a passport" : "FAIL Civil card read as a passport")
    if card != nil { failures += 1 }
}

do {  // two pictures: data page, then the page with the issue date
    var merged = PassportParser.parse([mrz1, mrz2])
    merged.merge(PassportParser.parse(["تاريخ الإصدار 15/02/2020"]))
    let ok = merged.issueDate == "2020-02-15" && merged.number == "X12345670"
        && !merged.notes.contains(PassportScan.noIssueDateNote) && !merged.notes.contains(PassportScan.noMRZNote)
    print(ok ? "ok   Two passport pages merged" : "FAIL Two passport pages merged: \(merged.summary) \(merged.notes)")
    if !ok { failures += 1 }
}

do {  // dates on the built-in screens: year first, in the right order after an Arabic word
    let d = "\u{200E}2027-01-30\u{200F}"
    let cases = [("2027-01-30", d), ("ينتهي 2027-01-30", "ينتهي \(d)"), ("من 2027-01-30 إلى 2027-01-30", "من \(d) إلى \(d)"),
                 ("رقم 2027-123-45 و12/3456", "رقم 2027-123-45 و12/3456")]
    for (text, want) in cases {
        let ok = Day.marked(text) == want
        print(ok ? "ok   Date in «\(text)»" : "FAIL Date in «\(text)»: \(Day.marked(text).unicodeScalars.map { String($0.value, radix: 16) })")
        if !ok { failures += 1 }
    }
}

if failures > 0 {
    print("\(failures) card-reading check(s) failed")
    exit(1)
}
print("all card-reading checks passed")
