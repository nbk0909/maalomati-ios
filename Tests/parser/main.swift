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

if failures > 0 {
    print("\(failures) card-reading check(s) failed")
    exit(1)
}
print("all card-reading checks passed")
