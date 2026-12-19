import Foundation
import UIKit

/// The shapes passed between the pages (JavaScript) and the app. Keys are the Swift property names; dates are "YYYY-MM-DD" or null.
enum JS {
    static func str(_ d: [String: Any], _ key: String) -> String {
        if let s = d[key] as? String { return s }
        if let n = d[key] as? NSNumber { return n.stringValue }
        return ""
    }

    static func date(_ d: [String: Any], _ key: String) -> String? {
        let s = str(d, key).trimmingCharacters(in: .whitespaces)
        return s.isEmpty ? nil : String(s.prefix(10))
    }

    static func int(_ d: [String: Any], _ key: String) -> Int? {
        if let n = d[key] as? NSNumber { return n.intValue }
        if let s = d[key] as? String { return Int(s) }
        return nil
    }

    static func dict(_ d: [String: Any], _ key: String) -> [String: Any] { d[key] as? [String: Any] ?? [:] }

    static func value(_ s: String?) -> Any { s ?? NSNull() }
    static func value(_ i: Int?) -> Any { i.map { NSNumber(value: $0) } ?? NSNull() }

    static func dataURL(_ data: Data?) -> Any {
        guard let data else { return NSNull() }
        return "data:image/jpeg;base64," + data.base64EncodedString()
    }

    /// "data:image/jpeg;base64,…" or plain base64 -> bytes.
    static func bytes(_ text: String) -> Data? {
        let base64 = text.range(of: "base64,").map { String(text[$0.upperBound...]) } ?? text
        return Data(base64Encoded: base64, options: .ignoreUnknownCharacters)
    }
}

extension DocKind {
    init?(js: String) {
        switch js {
        case "civil_card", "civilCard": self = .civilCard
        case "passport": self = .passport
        case "driving_license", "drivingLicense": self = .drivingLicense
        default: return nil
        }
    }
}

extension Doc {
    var json: [String: Any] {
        ["id": JS.value(id), "number": number, "issueDate": JS.value(issueDate), "expiryDate": JS.value(expiryDate),
         "issuingAuthority": issuingAuthority, "issuingCountry": issuingCountry, "issuePlace": issuePlace,
         "licenseType": licenseType, "status": status]
    }

    init(json d: [String: Any]) {
        self.init()
        id = JS.int(d, "id")
        number = JS.str(d, "number")
        issueDate = JS.date(d, "issueDate")
        expiryDate = JS.date(d, "expiryDate")
        issuingAuthority = JS.str(d, "issuingAuthority")
        issuingCountry = JS.str(d, "issuingCountry")
        issuePlace = JS.str(d, "issuePlace")
        licenseType = JS.str(d, "licenseType")
        status = JS.str(d, "status")
    }
}

extension Person {
    var json: [String: Any] {
        ["id": id, "civilId": civilId, "firstName": firstName, "secondName": secondName, "thirdName": thirdName, "lastName": lastName,
         "fullName": fullName, "nationality": nationality, "sponsor": sponsor, "occupation": occupation, "gender": gender,
         "birthDate": JS.value(birthDate), "phone": phone, "email": email, "address": address, "governorate": governorate,
         "area": area, "block": block, "street": street, "avenue": avenue, "plot": plot, "floor": floor, "unit": unit, "paci": paci,
         "bloodType": bloodType, "housingType": housingType, "notes": notes,
         "civilCard": civilCard.json, "passport": passport.json, "drivingLicense": drivingLicense.json]
    }

    init(json d: [String: Any]) {
        self.init()
        id = JS.int(d, "id") ?? 0
        civilId = JS.str(d, "civilId"); firstName = JS.str(d, "firstName"); secondName = JS.str(d, "secondName")
        thirdName = JS.str(d, "thirdName"); lastName = JS.str(d, "lastName"); fullName = JS.str(d, "fullName")
        nationality = JS.str(d, "nationality"); sponsor = JS.str(d, "sponsor"); occupation = JS.str(d, "occupation")
        gender = JS.str(d, "gender"); birthDate = JS.date(d, "birthDate"); phone = JS.str(d, "phone"); email = JS.str(d, "email")
        address = JS.str(d, "address"); governorate = JS.str(d, "governorate"); area = JS.str(d, "area"); block = JS.str(d, "block")
        street = JS.str(d, "street"); avenue = JS.str(d, "avenue"); plot = JS.str(d, "plot"); floor = JS.str(d, "floor")
        unit = JS.str(d, "unit"); paci = JS.str(d, "paci"); bloodType = JS.str(d, "bloodType"); housingType = JS.str(d, "housingType")
        notes = JS.str(d, "notes")
        civilCard = Doc(json: JS.dict(d, "civilCard"))
        passport = Doc(json: JS.dict(d, "passport"))
        drivingLicense = Doc(json: JS.dict(d, "drivingLicense"))
    }
}

extension Vehicle {
    var json: [String: Any] {
        ["id": id, "ownerId": ownerId, "plate": plate, "make": make, "model": model, "year": year, "color": color,
         "chassis": chassis, "engine": engine, "insuranceExpiry": JS.value(insuranceExpiry), "notes": notes,
         "license": ["id": JS.value(license.id), "number": license.number, "issueDate": JS.value(license.issueDate),
                     "expiryDate": JS.value(license.expiryDate), "registrationType": license.registrationType,
                     "issuingAuthority": license.issuingAuthority, "status": license.status] as [String: Any]]
    }

    init(json d: [String: Any]) {
        self.init()
        id = JS.int(d, "id") ?? 0
        ownerId = JS.int(d, "ownerId") ?? 0
        plate = JS.str(d, "plate"); make = JS.str(d, "make"); model = JS.str(d, "model"); year = JS.str(d, "year")
        color = JS.str(d, "color"); chassis = JS.str(d, "chassis"); engine = JS.str(d, "engine")
        insuranceExpiry = JS.date(d, "insuranceExpiry"); notes = JS.str(d, "notes")
        let l = JS.dict(d, "license")
        license = VehicleLicense(id: JS.int(l, "id"), number: JS.str(l, "number"), issueDate: JS.date(l, "issueDate"),
                                 expiryDate: JS.date(l, "expiryDate"), registrationType: JS.str(l, "registrationType"),
                                 issuingAuthority: JS.str(l, "issuingAuthority"), status: JS.str(l, "status"))
    }
}

extension PassportScan {
    var json: [String: Any] {
        ["number": number, "nameEnglish": nameEnglish, "nationality": nationality, "issuingCountry": issuingCountry,
         "gender": gender, "birthDate": JS.value(birthDate), "expiryDate": JS.value(expiryDate), "issueDate": JS.value(issueDate),
         "issuePlace": issuePlace, "issuePlaceRead": issuePlaceRead, "fromMRZ": fromMRZ, "notes": notes,
         "summary": summary.map { [$0.0, $0.1] }]
    }
}

extension ScanResult {
    var json: [String: Any] {
        var face: Data?
        if let image = self.face { face = ImageTools.jpeg(image) }
        return ["civilId": civilId, "cardNumber": cardNumber, "firstName": firstName, "secondName": secondName,
                "thirdName": thirdName, "lastName": lastName, "fullName": fullName, "nameEnglish": nameEnglish,
                "nationality": nationality, "gender": gender, "bloodType": bloodType, "birthDate": JS.value(birthDate),
                "expiryDate": JS.value(expiryDate), "area": area, "block": block, "street": street, "plot": plot, "paci": paci,
                "sponsor": sponsor, "occupation": occupation, "floor": floor, "unit": unit, "housingType": housingType,
                "face": JS.dataURL(face), "passport": passport?.json ?? NSNull(), "notes": notes,
                "summary": personSummary.map { [$0.0, $0.1] }]
    }
}
