// Checks that the civil-card reader fills nationality, gender and sponsor from sample OCR rows.
// Built on the CI runner with: swiftc Maalomati/Models.swift Maalomati/Lists.swift Maalomati/CardText.swift Tests/parser_main.swift
import Foundation

var failures = 0
func expect(_ name: String, _ rows: [String], nationality: String? = nil, gender: String? = nil, sponsor: String? = nil) {
    let r = CardParser.parse(rows)
    var problems: [String] = []
    if let nationality, r.nationality != nationality { problems.append("nationality «\(r.nationality)» != «\(nationality)»") }
    if let gender, r.gender != gender { problems.append("gender «\(r.gender)» != «\(gender)»") }
    if let sponsor, r.sponsor != sponsor { problems.append("sponsor «\(r.sponsor)» != «\(sponsor)»") }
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

if failures > 0 {
    print("\(failures) card-reading check(s) failed")
    exit(1)
}
print("all card-reading checks passed")
