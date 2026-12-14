import Foundation

/// The derived encryption key of this device (nil on a plain database or before unlocking).
final class Vault {
    static var key: Data?
    static var required = false

    static func text(_ value: String?) throws -> String {
        guard let value else { return "" }
        return try Crypto.decryptText(value, key: key)
    }

    static func date(_ value: String?) throws -> String? {
        let text = try self.text(value).trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : String(text.prefix(10))
    }

    static func bytes(_ base64: String?) throws -> Data? {
        guard let base64, let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters) else { return nil }
        return try Crypto.decryptBytes(data, key: key)
    }

    // SecretText: "" and nil stay as they are
    static func sealText(_ value: String) throws -> DBValue {
        if value.isEmpty { return .text("") }
        if let key { return .text(Crypto.encryptText(value, key: key)) }
        if required { throw Crypto.Locked() }
        return .text(value)
    }

    // SecretDate: encrypted ISO text, or a plain date on an unencrypted database
    static func sealDate(_ value: String?) throws -> DBValue {
        guard let value, !value.isEmpty else { return .text(nil) }
        let iso = String(value.prefix(10))
        if let key { return .text(Crypto.encryptText(iso, key: key)) }
        if required { throw Crypto.Locked() }
        return .text(iso)
    }

    static func sealBytes(_ data: Data) throws -> DBValue {
        if let key { return .bytes(Crypto.encryptBytes(data, key: key)) }
        if required { throw Crypto.Locked() }
        return .bytes(data)
    }
}

enum CryptoState { case off, unlocked, locked }

/// Every read and write of the program's data. Search, sorting and duplicate checks run here,
/// after decryption, because the server holds only encrypted values.
enum Store {
    static let personColumns = [
        "id", "civil_id", "first_name", "second_name", "third_name", "last_name", "full_name", "nationality", "gender",
        "birth_date", "phone", "email", "address", "address_governorate", "address_area", "address_block", "address_street",
        "address_avenue", "address_plot", "address_floor", "address_unit", "address_paci", "blood_type", "housing_type", "notes",
        "sponsor_name", "occupation",
    ]
    static let vehicleColumns = [
        "id", "owner_person_id", "plate_number", "make", "model", "vehicle_year", "color", "chassis_number",
        "engine_number", "insurance_expiry", "notes",
    ]
    static let vehicleLicenseColumns = ["id", "vehicle_id", "license_number", "issue_date", "expiry_date", "registration_type", "issuing_authority", "status"]

    // MARK: connection and encryption

    static func connect(_ config: ServerConfig) async throws -> CryptoState {
        await Database.shared.configure(config)
        let record = try await settingsRecord()
        guard let record else {
            Vault.required = false
            Vault.key = nil
            return .off
        }
        Vault.required = true
        if let saved = Keychain.get("data_key"), let key = Data(base64Encoded: saved), key.count == 64,
           Crypto.keyMatches(key, settingsJSON: record) {
            Vault.key = key
            return .unlocked
        }
        Vault.key = nil
        return .locked
    }

    static func settingsRecord() async throws -> String? {
        try await Database.shared.run { db in
            try await db.rows("SELECT value::text AS value FROM settings WHERE key = $1", [Crypto.settingKey]).first?["value"]
        }
    }

    /// Checks the passphrase; on success keeps the derived key in the Keychain (the passphrase itself is never stored).
    static func unlock(_ passphrase: String) async throws -> Bool {
        guard let record = try await settingsRecord() else { return false }
        let key = await Task.detached { Crypto.keyFromSettings(passphrase, settingsJSON: record) }.value
        guard let key else { return false }
        Vault.key = key
        Vault.required = true
        Keychain.set("data_key", key.base64EncodedString())
        return true
    }

    /// Same as unlock, with the saved key itself (base64, as the Pythonista app and the laptop keep it).
    static func unlock(withKey text: String) async throws -> Bool {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines).filter { !$0.isWhitespace }
        guard let key = Data(base64Encoded: cleaned), key.count == 64 else { return false }
        guard let record = try await settingsRecord(), Crypto.keyMatches(key, settingsJSON: record) else { return false }
        Vault.key = key
        Vault.required = true
        Keychain.set("data_key", key.base64EncodedString())
        return true
    }

    static func serverCounts(using database: Database = .shared) async throws -> [(String, Int)] {
        try await database.run { db in
            var out: [(String, Int)] = []
            for (table, label) in [("persons", "أفراد"), ("vehicles", "مركبات"), ("users", "مستخدمين")] {
                let rows = try await db.rows("SELECT count(*)::text AS n FROM \"\(table)\"")
                out.append((label, Int(rows.first?["n"] ?? "0") ?? 0))
            }
            return out
        }
    }

    // MARK: users and roles

    private static func parsePermissions(_ json: String?) -> [String] {
        guard let json, let data = json.data(using: .utf8),
              let list = try? JSONSerialization.jsonObject(with: data) as? [String] else { return [] }
        return list
    }

    private static func permissionsJSON(_ codes: [String]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: codes), let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text.replacingOccurrences(of: "\",\"", with: "\", \"")
    }

    static func listRoles() async throws -> [Role] {
        try await Database.shared.run { db in
            let roles = try await db.select("roles", ["id", "name", "description", "permissions_json", "is_system"])
            let users = try await db.select("users", ["role_id"])
            return roles.map { row in
                let id = Int(row["id"] ?? "") ?? 0
                return Role(id: id, name: row["name"] ?? "", description: row["description"] ?? "",
                            permissions: parsePermissions(row["permissions_json"]), isSystem: row["is_system"] == "true",
                            usersCount: users.filter { Int($0["role_id"] ?? "") == id }.count)
            }.sorted { $0.name < $1.name }
        }
    }

    static func listUsers() async throws -> [AppUser] {
        let roles = try await listRoles()
        return try await Database.shared.run { db in
            let rows = try await db.select("users", ["id", "username", "full_name", "email", "password_hash", "role_id", "is_active"])
            return try rows.map { row in
                let roleId = Int(row["role_id"] ?? "") ?? 0
                let role = roles.first { $0.id == roleId }
                return AppUser(id: Int(row["id"] ?? "") ?? 0, username: row["username"] ?? "", fullName: try Vault.text(row["full_name"]),
                               email: try Vault.text(row["email"]), roleId: roleId, roleName: role?.name ?? "",
                               isActive: row["is_active"] == "true", permissions: role?.permissions ?? [])
            }.sorted { $0.fullName < $1.fullName }
        }
    }

    static func authenticate(_ username: String, _ password: String) async throws -> AppUser? {
        let name = username.trimmingCharacters(in: .whitespaces)
        let found = try await Database.shared.run { db in
            try await db.select("users", ["id", "password_hash", "is_active"], where: "username = $1", [name]).first
        }
        guard let found, found["is_active"] == "true", let hash = found["password_hash"] else { return nil }
        let ok = await Task.detached { Crypto.verifyPassword(password, stored: hash) }.value
        guard ok else { return nil }
        return try await listUsers().first { String($0.id) == found["id"] }
    }

    /// Forgot-password reset: sets a new login password for one user. Reachable only from the login screen,
    /// which the app shows after the server connection works and the encryption key is unlocked.
    static func resetPassword(username: String, newPassword: String) async throws -> String {
        let name = username.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { throw AppError("أدخل اسم المستخدم.") }
        if newPassword.count < 4 { throw AppError("كلمة المرور الجديدة قصيرة جداً.") }
        let rows = try await Database.shared.run { db in try await db.select("users", ["id", "username", "is_active"]) }
        guard let row = rows.first(where: { ($0["username"] ?? "").lowercased() == name.lowercased() }),
              let id = Int(row["id"] ?? "") else { throw AppError("لا يوجد مستخدم بهذا الاسم.") }
        let hash = await Task.detached { Crypto.hashPassword(newPassword) }.value
        let values: [(String, DBValue)] = [("password_hash", .text(hash)), ("updated_at", .text(Day.utcStamp()))]
        try await Database.shared.transaction { db in try await db.update("users", id: id, values) }
        return row["is_active"] == "true" ? (row["username"] ?? name) : ""
    }

    static func saveRole(_ role: Role) async throws {
        let name = role.name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { throw AppError("اسم الدور مطلوب.") }
        let others = try await listRoles().filter { $0.id != role.id }
        if others.contains(where: { $0.name.lowercased() == name.lowercased() }) { throw AppError("اسم الدور مستخدم مسبقاً.") }
        let values: [(String, DBValue)] = [
            ("name", .text(name)),
            ("description", .text(role.description.trimmingCharacters(in: .whitespaces))),
            ("permissions_json", .text(permissionsJSON(role.permissions))),
            ("is_system", .text(role.isSystem ? "true" : "false")),
        ]
        try await Database.shared.transaction { db in
            if role.id == 0 { try await db.insert("roles", values) } else { try await db.update("roles", id: role.id, values) }
        }
    }

    static func deleteRole(_ role: Role) async throws {
        if role.isSystem { throw AppError("لا يمكن حذف دور نظام افتراضي.") }
        let current = try await listRoles().first { $0.id == role.id }
        if (current?.usersCount ?? 0) > 0 { throw AppError("لا يمكن حذف الدور لأنه مرتبط بمستخدمين.") }
        try await Database.shared.transaction { db in try await db.delete("roles", id: role.id) }
    }

    static func saveUser(_ user: AppUser, password: String) async throws {
        let username = user.username.trimmingCharacters(in: .whitespaces)
        let fullName = user.fullName.trimmingCharacters(in: .whitespaces)
        if username.isEmpty { throw AppError("اسم المستخدم مطلوب.") }
        if fullName.isEmpty { throw AppError("الاسم الكامل مطلوب.") }
        if user.roleId == 0 { throw AppError("يجب اختيار دور للمستخدم.") }
        if user.id == 0 && password.isEmpty { throw AppError("كلمة المرور مطلوبة عند إنشاء مستخدم جديد.") }
        let existing = try await Database.shared.run { db in try await db.select("users", ["id", "username"]) }
        if existing.contains(where: { ($0["username"] ?? "").lowercased() == username.lowercased() && Int($0["id"] ?? "") != user.id }) {
            throw AppError("اسم المستخدم مستخدم مسبقاً.")
        }
        let now = Day.utcStamp()
        var values: [(String, DBValue)] = [
            ("username", .text(username)),
            ("full_name", try Vault.sealText(fullName)),
            ("email", try Vault.sealText(user.email.trimmingCharacters(in: .whitespaces))),
            ("role_id", .text(String(user.roleId))),
            ("is_active", .text(user.isActive ? "true" : "false")),
            ("updated_at", .text(now)),
        ]
        if !password.isEmpty {
            let hash = await Task.detached { Crypto.hashPassword(password) }.value
            values.append(("password_hash", .text(hash)))
        }
        let insertValues = values + [("created_at", .text(now))]
        let updateValues = values
        try await Database.shared.transaction { db in
            if user.id == 0 {
                try await db.insert("users", insertValues)
            } else {
                try await db.update("users", id: user.id, updateValues)
            }
        }
    }

    static func deleteUser(_ user: AppUser, currentUserId: Int) async throws {
        if user.id == currentUserId { throw AppError("لا يمكن حذف المستخدم الحالي أثناء تسجيل الدخول.") }
        try await Database.shared.transaction { db in try await db.delete("users", id: user.id) }
    }

    // MARK: settings

    static let defaultSettings: [String: String] = [
        "notification_days_before": "30", "auto_notifications_enabled": "1", "auto_notification_interval_minutes": "15",
        "email_enabled": "0", "smtp_host": "", "smtp_port": "587", "smtp_username": "", "smtp_password": "",
        "smtp_from_email": "", "notification_recipients": "", "smtp_use_tls": "1", "whatsapp_enabled": "0",
        "whatsapp_recipients": "", "whatsapp_delivery_mode": "browser", "whatsapp_api_token": "",
        "whatsapp_business_account_id": "", "whatsapp_phone_number_id": "",
        "whatsapp_template_name": "single_document_expiry_alert_v2", "whatsapp_template_language": "ar",
        "whatsapp_template_variables": "{document};{owner};{number};{expiry};{status};{today}",
    ]

    static func settings() async throws -> [String: String] {
        let rows = try await Database.shared.run { db in try await db.select("settings", ["key", "value"]) }
        var data = defaultSettings
        for row in rows {
            guard let key = row["key"] else { continue }
            data[key] = key.hasPrefix("_") ? (row["value"] ?? "") : ((try? Vault.text(row["value"])) ?? "")
        }
        return data
    }

    static func saveSettings(_ values: [String: String]) async throws {
        try await Database.shared.transaction { db in
            let existing = try await db.select("settings", ["id", "key"])
            for (key, value) in values {
                let stored: DBValue = key.hasPrefix("_") || value.isEmpty ? .text(value) : try Vault.sealText(value)
                if let row = existing.first(where: { $0["key"] == key }), let id = Int(row["id"] ?? "") {
                    try await db.update("settings", id: id, [("value", stored)])
                } else {
                    try await db.insert("settings", [("key", .text(key)), ("value", stored)])
                }
            }
        }
    }

    // MARK: people, documents, vehicles

    private static func doc(_ row: DBRow?, _ kind: DocKind) throws -> Doc {
        guard let row else { return Doc() }
        var doc = Doc(id: Int(row["id"] ?? ""))
        doc.number = try Vault.text(row[kind.numberColumn])
        doc.issueDate = try Vault.date(row["issue_date"])
        doc.expiryDate = try Vault.date(row["expiry_date"])
        doc.issuingAuthority = try Vault.text(row["issuing_authority"])
        doc.issuingCountry = try Vault.text(row["issuing_country"])
        doc.issuePlace = try Vault.text(row["issue_place"])
        doc.licenseType = try Vault.text(row["license_type"])
        doc.status = try Vault.text(row["status"])
        return doc
    }

    static func snapshot() async throws -> Snapshot {
        try await Database.shared.run { db in
            let people = try await db.select("persons", personColumns)
            var docs: [DocKind: [Int: DBRow]] = [:]
            for kind in DocKind.allCases {
                let rows = try await db.select(kind.table, ["id", "person_id"] + kind.columns)
                var byPerson: [Int: DBRow] = [:]
                for row in rows { if let pid = Int(row["person_id"] ?? "") { byPerson[pid] = row } }
                docs[kind] = byPerson
            }
            let vehicleRows = try await db.select("vehicles", vehicleColumns)
            let licenseRows = try await db.select("vehicle_licenses", vehicleLicenseColumns)

            var snapshot = Snapshot()
            for row in people {
                let id = Int(row["id"] ?? "") ?? 0
                var p = Person(id: id)
                p.civilId = try Vault.text(row["civil_id"])
                p.firstName = try Vault.text(row["first_name"])
                p.secondName = try Vault.text(row["second_name"])
                p.thirdName = try Vault.text(row["third_name"])
                p.lastName = try Vault.text(row["last_name"])
                p.fullName = try Vault.text(row["full_name"])
                p.nationality = try Vault.text(row["nationality"])
                p.sponsor = try Vault.text(row["sponsor_name"])
                p.occupation = try Vault.text(row["occupation"])
                p.gender = try Vault.text(row["gender"])
                p.birthDate = try Vault.date(row["birth_date"])
                p.phone = try Vault.text(row["phone"])
                p.email = try Vault.text(row["email"])
                p.address = try Vault.text(row["address"])
                p.governorate = try Vault.text(row["address_governorate"])
                p.area = try Vault.text(row["address_area"])
                p.block = try Vault.text(row["address_block"])
                p.street = try Vault.text(row["address_street"])
                p.avenue = try Vault.text(row["address_avenue"])
                p.plot = try Vault.text(row["address_plot"])
                p.floor = try Vault.text(row["address_floor"])
                p.unit = try Vault.text(row["address_unit"])
                p.paci = try Vault.text(row["address_paci"])
                p.bloodType = try Vault.text(row["blood_type"])
                p.housingType = try Vault.text(row["housing_type"])
                p.notes = try Vault.text(row["notes"])
                p.civilCard = try doc(docs[.civilCard]?[id], .civilCard)
                p.passport = try doc(docs[.passport]?[id], .passport)
                p.drivingLicense = try doc(docs[.drivingLicense]?[id], .drivingLicense)
                snapshot.persons.append(p)
            }
            snapshot.persons.sort { $0.fullName < $1.fullName }

            var licenses: [Int: DBRow] = [:]
            for row in licenseRows { if let vid = Int(row["vehicle_id"] ?? "") { licenses[vid] = row } }
            for row in vehicleRows {
                let id = Int(row["id"] ?? "") ?? 0
                var v = Vehicle(id: id, ownerId: Int(row["owner_person_id"] ?? "") ?? 0)
                v.plate = try Vault.text(row["plate_number"])
                v.make = try Vault.text(row["make"])
                v.model = try Vault.text(row["model"])
                v.year = try Vault.text(row["vehicle_year"])
                v.color = try Vault.text(row["color"])
                v.chassis = try Vault.text(row["chassis_number"])
                v.engine = try Vault.text(row["engine_number"])
                v.insuranceExpiry = try Vault.date(row["insurance_expiry"])
                v.notes = try Vault.text(row["notes"])
                if let l = licenses[id] {
                    v.license = VehicleLicense(
                        id: Int(l["id"] ?? ""), number: try Vault.text(l["license_number"]), issueDate: try Vault.date(l["issue_date"]),
                        expiryDate: try Vault.date(l["expiry_date"]), registrationType: try Vault.text(l["registration_type"]),
                        issuingAuthority: try Vault.text(l["issuing_authority"]), status: try Vault.text(l["status"]))
                }
                snapshot.vehicles.append(v)
            }
            snapshot.vehicles.sort { $0.plate < $1.plate }
            return snapshot
        }
    }

    static func photo(_ personId: Int) async throws -> Data? {
        try await Database.shared.run { db in
            let row = try await db.select("person_photos", ["image"], where: "person_id = $1::integer", [String(personId)]).first
            return try Vault.bytes(row?["image"])
        }
    }

    private static func docValues(_ kind: DocKind, _ doc: Doc) throws -> [(String, DBValue)] {
        let status = Rules.status(expiry: doc.expiryDate, current: doc.status)
        var values: [(String, DBValue)] = [
            (kind.numberColumn, try Vault.sealText(doc.number.trimmingCharacters(in: .whitespaces))),
            ("issue_date", try Vault.sealDate(doc.issueDate)),
            ("expiry_date", try Vault.sealDate(doc.expiryDate)),
            ("status", try Vault.sealText(status)),
        ]
        switch kind {
        case .civilCard:
            values.append(("issuing_authority", try Vault.sealText(doc.issuingAuthority)))
        case .passport:
            values.append(("issuing_country", try Vault.sealText(doc.issuingCountry)))
            values.append(("issue_place", try Vault.sealText(doc.issuePlace)))
        case .drivingLicense:
            values.append(("license_type", try Vault.sealText(doc.licenseType)))
            values.append(("issuing_authority", try Vault.sealText(doc.issuingAuthority)))
        }
        return values
    }

    /// A new, empty document row (what the ORM creates with CivilCard(person_id=…)).
    private static func emptyDocValues(_ kind: DocKind, personId: Int) throws -> [(String, DBValue)] {
        var values: [(String, DBValue)] = [("person_id", .text(String(personId))), (kind.numberColumn, .text("")), ("status", try Vault.sealText("ساري"))]
        switch kind {
        case .civilCard: values.append(("issuing_authority", .text("")))
        case .passport: values += [("issuing_country", .text("")), ("issue_place", .text(""))]
        case .drivingLicense: values += [("license_type", .text("")), ("issuing_authority", .text(""))]
        }
        return values
    }

    enum PhotoChange { case same, set(Data), remove }

    /// save_person: the person, the documents given, and the photo, in one transaction.
    @discardableResult
    static func savePerson(_ input: Person, documents: [DocKind], photo: PhotoChange) async throws -> Int {
        let civilId = input.civilId.trimmingCharacters(in: .whitespaces)
        if civilId.isEmpty { throw AppError("الرقم المدني مطلوب.") }
        if input.firstName.trimmingCharacters(in: .whitespaces).isEmpty { throw AppError("الاسم الأول مطلوب.") }

        let all = try await snapshot()
        if all.persons.contains(where: { $0.id != input.id && $0.civilId.trimmingCharacters(in: .whitespaces) == civilId }) {
            throw AppError("الرقم المدني مستخدم مسبقاً.")
        }
        if input.id != 0 && all.person(input.id) == nil { throw AppError("تعذر العثور على الفرد.") }

        func t(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
        let full = Rules.fullName(explicit: input.fullName, parts: [input.firstName, input.secondName, input.thirdName, input.lastName])
        let composed = Rules.composeAddress(area: input.area, block: input.block, street: input.street, avenue: input.avenue,
                                            plot: input.plot, floor: input.floor, unit: input.unit, housing: input.housingType, paci: input.paci)
        let now = Day.utcStamp()
        let values: [(String, DBValue)] = [
            ("civil_id", try Vault.sealText(civilId)),
            ("first_name", try Vault.sealText(t(input.firstName))),
            ("second_name", try Vault.sealText(t(input.secondName))),
            ("third_name", try Vault.sealText(t(input.thirdName))),
            ("last_name", try Vault.sealText(t(input.lastName))),
            ("full_name", try Vault.sealText(full)),
            ("nationality", try Vault.sealText(t(input.nationality))),
            ("sponsor_name", try Vault.sealText(Rules.isKuwaiti(input.nationality) ? "" : t(input.sponsor))),
            ("occupation", try Vault.sealText(t(input.occupation))),
            ("gender", try Vault.sealText(t(input.gender))),
            ("birth_date", try Vault.sealDate(input.birthDate)),
            ("phone", try Vault.sealText(t(input.phone))),
            ("email", try Vault.sealText(t(input.email))),
            ("blood_type", try Vault.sealText(t(input.bloodType))),
            ("address_area", try Vault.sealText(t(input.area))),
            ("address_block", try Vault.sealText(t(input.block))),
            ("address_street", try Vault.sealText(t(input.street))),
            ("address_avenue", try Vault.sealText(t(input.avenue))),
            ("address_plot", try Vault.sealText(t(input.plot))),
            ("address_floor", try Vault.sealText(t(input.floor))),
            ("address_unit", try Vault.sealText(t(input.unit))),
            ("housing_type", try Vault.sealText(t(input.housingType))),
            ("address_paci", try Vault.sealText(t(input.paci))),
            ("address", try Vault.sealText(composed.isEmpty ? t(input.address) : composed)),
            ("notes", try Vault.sealText(t(input.notes))),
            ("updated_at", .text(now)),
        ]
        var docValueSets: [DocKind: [(String, DBValue)]] = [:]
        for kind in documents { docValueSets[kind] = try docValues(kind, input.doc(kind)) }
        var photoValue: DBValue = .bytes(nil)
        if case .set(let data) = photo { photoValue = try Vault.sealBytes(data) }
        // first sponsor name / occupation: add the empty column (existing rows are not touched)
        if !Rules.isKuwaiti(input.nationality) && !t(input.sponsor).isEmpty {
            try await Database.shared.ensureTextColumn("persons", "sponsor_name")
        }
        if !t(input.occupation).isEmpty {
            try await Database.shared.ensureTextColumn("persons", "occupation")
        }
        let insertValues = values + [("created_at", .text(now))]
        let updateValues = values
        let sealedPhoto = photoValue
        let docSets = docValueSets

        return try await Database.shared.transaction { db in
            var personId = input.id
            if personId == 0 {
                guard let newId = try await db.insert("persons", insertValues) else { throw AppError("تعذر حفظ الفرد.") }
                personId = newId
            } else {
                try await db.update("persons", id: personId, updateValues)
            }
            for kind in DocKind.allCases {
                let existing = try await db.select(kind.table, ["id"], where: "person_id = $1::integer", [String(personId)]).first
                var docId = Int(existing?["id"] ?? "")
                if docId == nil {
                    docId = try await db.insert(kind.table, try emptyDocValues(kind, personId: personId))
                }
                if let set = docSets[kind], let docId { try await db.update(kind.table, id: docId, set) }
            }
            switch photo {
            case .same: break
            case .remove:
                try await db.delete("person_photos", key: "person_id", id: personId)
            case .set:
                let exists = try await db.select("person_photos", ["person_id"], where: "person_id = $1::integer", [String(personId)]).first != nil
                if exists {
                    try await db.update("person_photos", key: "person_id", id: personId, [("image", sealedPhoto), ("updated_at", .text(now))])
                } else {
                    try await db.insert("person_photos", [("person_id", .text(String(personId))), ("image", sealedPhoto), ("updated_at", .text(now))], returning: nil)
                }
            }
            return personId
        }
    }

    /// update_document: one document of a person, from its own page.
    static func updateDocument(personId: Int, kind: DocKind, doc: Doc) async throws {
        let set = try docValues(kind, doc)
        let empty = try emptyDocValues(kind, personId: personId)
        try await Database.shared.transaction { db in
            let person = try await db.select("persons", ["id"], where: "id = $1::integer", [String(personId)]).first
            if person == nil { throw AppError("تعذر العثور على الفرد.") }
            let existing = try await db.select(kind.table, ["id"], where: "person_id = $1::integer", [String(personId)]).first
            var docId = Int(existing?["id"] ?? "")
            if docId == nil { docId = try await db.insert(kind.table, empty) }
            if let docId { try await db.update(kind.table, id: docId, set) }
        }
    }

    static func deletePerson(_ personId: Int) async throws {
        try await Database.shared.transaction { db in
            let vehicles = try await db.select("vehicles", ["id"], where: "owner_person_id = $1::integer", [String(personId)])
            if !vehicles.isEmpty { throw AppError("لا يمكن حذف الفرد لوجود مركبات مرتبطة به.") }
            try await db.delete("person_photos", key: "person_id", id: personId)
            for kind in DocKind.allCases { try await db.delete(kind.table, key: "person_id", id: personId) }
            try await db.delete("persons", id: personId)
        }
    }

    static func saveVehicle(_ input: Vehicle) async throws {
        if input.ownerId == 0 { throw AppError("يجب اختيار مالك المركبة.") }
        let plate = input.plate.trimmingCharacters(in: .whitespaces)
        if plate.isEmpty { throw AppError("رقم اللوحة مطلوب.") }
        let all = try await snapshot()
        if all.vehicles.contains(where: { $0.id != input.id && $0.plate.trimmingCharacters(in: .whitespaces) == plate }) {
            throw AppError("رقم اللوحة مستخدم مسبقاً.")
        }
        if input.id != 0 && all.vehicle(input.id) == nil { throw AppError("تعذر العثور على المركبة.") }
        func t(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
        let now = Day.utcStamp()
        let values: [(String, DBValue)] = [
            ("owner_person_id", .text(String(input.ownerId))),
            ("plate_number", try Vault.sealText(plate)),
            ("make", try Vault.sealText(t(input.make))),
            ("model", try Vault.sealText(t(input.model))),
            ("vehicle_year", try Vault.sealText(t(input.year))),
            ("color", try Vault.sealText(t(input.color))),
            ("chassis_number", try Vault.sealText(t(input.chassis))),
            ("engine_number", try Vault.sealText(t(input.engine))),
            ("insurance_expiry", try Vault.sealDate(input.insuranceExpiry)),
            ("notes", try Vault.sealText(t(input.notes))),
            ("updated_at", .text(now)),
        ]
        let l = input.license
        let licenseValues: [(String, DBValue)] = [
            ("license_number", try Vault.sealText(t(l.number))),
            ("issue_date", try Vault.sealDate(l.issueDate)),
            ("expiry_date", try Vault.sealDate(l.expiryDate)),
            ("registration_type", try Vault.sealText(t(l.registrationType))),
            ("issuing_authority", try Vault.sealText(t(l.issuingAuthority))),
            ("status", try Vault.sealText(Rules.status(expiry: l.expiryDate, current: l.status))),
        ]
        let insertValues = values + [("created_at", .text(now))]
        let updateValues = values
        try await Database.shared.transaction { db in
            var vehicleId = input.id
            if vehicleId == 0 {
                guard let newId = try await db.insert("vehicles", insertValues) else { throw AppError("تعذر حفظ المركبة.") }
                vehicleId = newId
            } else {
                try await db.update("vehicles", id: vehicleId, updateValues)
            }
            let existing = try await db.select("vehicle_licenses", ["id"], where: "vehicle_id = $1::integer", [String(vehicleId)]).first
            if let id = Int(existing?["id"] ?? "") {
                try await db.update("vehicle_licenses", id: id, licenseValues)
            } else {
                try await db.insert("vehicle_licenses", [("vehicle_id", .text(String(vehicleId)))] + licenseValues)
            }
        }
    }

    static func deleteVehicle(_ vehicleId: Int) async throws {
        try await Database.shared.transaction { db in
            try await db.delete("vehicle_licenses", key: "vehicle_id", id: vehicleId)
            try await db.delete("vehicles", id: vehicleId)
        }
    }

    // MARK: alerts

    static func expiringItems(_ snapshot: Snapshot, days: Int) -> [ExpiringItem] {
        let limit = Day.iso(Day.calendar.date(byAdding: .day, value: days, to: Day.date(Day.todayISO) ?? Date())) ?? Day.todayISO
        var items: [ExpiringItem] = []
        func add(_ entity: ExpiringItem.Entity, _ id: Int, _ owner: String, _ phone: String, _ name: String, _ number: String, _ expiry: String?) {
            guard let expiry, expiry <= limit else { return }
            items.append(ExpiringItem(entity: entity, entityId: id, ownerName: owner, ownerPhone: phone, documentName: name,
                                      documentNumber: number, expiryDate: expiry, daysRemaining: Day.until(expiry)))
        }
        for p in snapshot.persons {
            add(.civilCard, p.id, p.fullName, p.phone, "البطاقة المدنية", p.civilCard.number, p.civilCard.expiryDate)
            add(.passport, p.id, p.fullName, p.phone, "جواز السفر", p.passport.number, p.passport.expiryDate)
            add(.drivingLicense, p.id, p.fullName, p.phone, "رخصة القيادة", p.drivingLicense.number, p.drivingLicense.expiryDate)
        }
        for v in snapshot.vehicles {
            let owner = snapshot.person(v.ownerId)
            add(.vehicleLicense, v.id, owner?.fullName ?? "", owner?.phone ?? "", "رخصة المركبة",
                v.license.number.isEmpty ? v.plate : v.license.number, v.license.expiryDate)
        }
        return items.sorted { ($0.expiryDate, $0.ownerName) < ($1.expiryDate, $1.ownerName) }
    }
}
