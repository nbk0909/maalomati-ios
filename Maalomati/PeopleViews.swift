import PhotosUI
import SwiftUI
import UIKit

// MARK: shared pieces

struct EmptyNote: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 15)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity).padding(30)
    }
}

struct SearchBox: View {
    let hint: String
    @Binding var text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
            TextField(hint, text: $text).foregroundStyle(Theme.text).autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted) }
            }
        }
        .padding(12)
        .background(Theme.field)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

func docStatus(_ doc: Doc) -> (String, (Color, Color)) {
    let status = Rules.status(expiry: doc.expiryDate, current: doc.status)
    if Rules.closedStatuses.contains(status) { return (status, (Theme.muted, Theme.neutralSoft)) }
    let days = Day.until(doc.expiryDate)
    if days == nil { return (status, (Theme.muted, Theme.neutralSoft)) }
    return (status, Theme.statusColors(days))
}

func docRows(_ kind: DocKind, _ doc: Doc) -> [(String, String, Color?)] {
    let days = Day.until(doc.expiryDate)
    var rows: [(String, String, Color?)] = [(kind.numberLabel, doc.number, nil)]
    if kind == .drivingLicense { rows.append(("نوع الرخصة", doc.licenseType, nil)) }
    rows.append(("تاريخ الإصدار", doc.issueDate ?? "", nil))
    rows.append(("تاريخ الانتهاء", doc.expiryDate ?? "", nil))
    rows.append(("المتبقي", Rules.daysText(days), days == nil ? nil : Theme.statusColors(days).0))
    if kind == .passport {
        rows.append(("دولة الإصدار", doc.issuingCountry, nil))
        rows.append(("مكان الإصدار", doc.issuePlace, nil))
    } else {
        rows.append(("جهة الإصدار", doc.issuingAuthority, nil))
    }
    rows.append(("الحالة", doc.isRecorded ? docStatus(doc).0 : "", nil))
    return rows
}

func openURL(_ text: String) {
    guard let url = URL(string: text) else { return }
    UIApplication.shared.open(url)
}

struct ContactButtons: View {
    let phone: String
    var message = ""

    var body: some View {
        let digits = Rules.phoneDigits(phone)
        if !digits.isEmpty {
            HStack(spacing: 10) {
                BigButton(title: "اتصال", icon: "phone.fill", kind: .secondary) { openURL("tel:+\(digits)") }
                BigButton(title: "واتساب", icon: "message.fill", kind: .secondary) {
                    let text = message.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                    openURL("https://wa.me/\(digits)" + (text.isEmpty ? "" : "?text=\(text)"))
                }
            }
        }
    }
}

// MARK: lists

struct PeopleView: View {
    @EnvironmentObject var app: AppState
    @State private var search = ""

    var body: some View {
        let shown = app.snapshot.persons.filter {
            Rules.matches(search, $0.fullName, $0.civilId, $0.phone, $0.civilCard.number, $0.passport.number, $0.drivingLicense.number, $0.sponsor, $0.occupation)
        }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                SearchBox(hint: "بحث بالاسم أو الرقم المدني أو الهاتف…", text: $search)
                LoadingState()
                Text("\(shown.count) شخص").font(.system(size: 13)).foregroundStyle(Theme.muted)
                CardBox(padding: 0) {
                    if shown.isEmpty && app.loaded { EmptyNote(text: "لا يوجد أشخاص") }
                    ForEach(shown) { person in
                        let days = Day.until(person.civilCard.expiryDate)
                        NavigationLink(value: Route.person(person.id)) {
                            RowView(title: person.fullName, subtitle: "الرقم المدني: \(person.civilId)",
                                    badge: Rules.shortDays(days), badgeColors: Theme.statusColors(days),
                                    avatar: Rules.initials(person.fullName))
                        }
                        .buttonStyle(.plain)
                        if person.id != shown.last?.id { Divider().overlay(Theme.border.opacity(0.5)) }
                    }
                }
            }
            .padding()
        }
        .screenBackground()
        .refreshable { app.reload() }
        .navigationTitle("الأشخاص")
        .toolbar {
            if app.can("persons.add") {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink(value: Route.personForm(nil)) { Image(systemName: "plus") }
                }
            }
        }
    }
}

struct DocumentListView: View {
    @EnvironmentObject var app: AppState
    let kind: DocKind
    @State private var search = ""
    @State private var filter = 0

    var body: some View {
        let recorded = app.snapshot.persons.filter { $0.doc(kind).isRecorded }
        let searched = recorded.filter { Rules.matches(search, $0.fullName, $0.civilId, $0.doc(kind).number) }
        let shown: [Person] = searched.filter { person in
            let days = Day.until(person.doc(kind).expiryDate)
            switch filter {
            case 1: return (days ?? 1) < 0
            case 2: return days.map { $0 >= 0 && $0 <= 30 } ?? false
            default: return true
            }
        }
        .sorted { ($0.doc(kind).expiryDate ?? "9999") < ($1.doc(kind).expiryDate ?? "9999") }

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                SearchBox(hint: kind.searchHint, text: $search)
                Picker("", selection: $filter) {
                    Text("الكل").tag(0)
                    Text("منتهية").tag(1)
                    Text("خلال ٣٠ يوم").tag(2)
                }
                .pickerStyle(.segmented)
                LoadingState()
                Text("\(shown.count) من \(recorded.count)").font(.system(size: 13)).foregroundStyle(Theme.muted)
                CardBox(padding: 0) {
                    if shown.isEmpty && app.loaded { EmptyNote(text: "لا توجد سجلات") }
                    ForEach(shown) { person in
                        let doc = person.doc(kind)
                        let days = Day.until(doc.expiryDate)
                        NavigationLink(value: Route.document(kind, person.id)) {
                            RowView(title: person.fullName,
                                    subtitle: [doc.number, doc.expiryDate.map { "ينتهي \($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · "),
                                    badge: Rules.shortDays(days), badgeColors: Theme.statusColors(days),
                                    icon: kind.icon, iconColors: Theme.statusColors(days))
                        }
                        .buttonStyle(.plain)
                        if person.id != shown.last?.id { Divider().overlay(Theme.border.opacity(0.5)) }
                    }
                }
            }
            .padding()
        }
        .screenBackground()
        .refreshable { app.reload() }
        .navigationTitle(kind.listTitle)
    }
}

// MARK: person page (the civil card page)

struct PersonPhoto: View {
    let personId: Int
    let name: String
    var size: CGFloat = 92
    @EnvironmentObject var app: AppState
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: size, height: size * 1.2)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                Avatar(text: Rules.initials(name), size: size)
            }
        }
        .task(id: app.dataVersion) {
            if let data = try? await Store.photo(personId) { image = UIImage(data: data) } else { image = nil }
        }
    }
}

struct PersonDetailView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let personId: Int
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            if let person = app.snapshot.person(personId) {
                content(person)
            } else {
                LoadingState()
                if app.loaded { EmptyNote(text: "تعذر العثور على الشخص") }
            }
        }
        .screenBackground()
        .refreshable { app.reload() }
        .navigationTitle(DocKind.civilCard.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if app.can("persons.edit") {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink(value: Route.personForm(personId)) { Text("تعديل") }
                }
            }
        }
        .confirmationDialog("حذف هذا الشخص ووثائقه؟", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("حذف نهائياً", role: .destructive) {
                app.run({ try await Store.deletePerson(personId) }) { _ in
                    app.changed()
                    app.flash("تم الحذف")
                    dismiss()
                }
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("لا يمكن التراجع عن الحذف.")
        }
    }

    @ViewBuilder
    private func content(_ person: Person) -> some View {
        let card = person.civilCard
        let (status, colors) = docStatus(card)
        let vehicles = app.snapshot.vehicles(of: person.id)
        VStack(alignment: .leading, spacing: 16) {
            CardBox(padding: 16) {
                VStack(spacing: 12) {
                    PersonPhoto(personId: person.id, name: person.fullName)
                    VStack(alignment: .center, spacing: 6) {
                        Text(person.fullName).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.text)
                            .multilineTextAlignment(.center)
                        Text("الرقم المدني").font(.system(size: 12)).foregroundStyle(Theme.muted)
                        Text(person.civilId).font(.system(size: 18, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Theme.accentText).textSelection(.enabled)
                        if card.isRecorded {
                            Chip(text: [status, Rules.daysText(Day.until(card.expiryDate))].filter { !$0.isEmpty }.joined(separator: " · "), colors: colors)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            ContactButtons(phone: person.phone)

            InfoSection(title: "بيانات البطاقة", icon: DocKind.civilCard.icon, rows: docRows(.civilCard, card))

            SectionTitle(title: "الوثائق والمركبات", icon: "folder")
            CardBox(padding: 0) {
                ForEach([DocKind.passport, .drivingLicense]) { kind in
                    let doc = person.doc(kind)
                    let days = Day.until(doc.expiryDate)
                    NavigationLink(value: Route.document(kind, person.id)) {
                        RowView(title: kind.title,
                                subtitle: doc.isRecorded ? [doc.number, doc.expiryDate.map { "ينتهي \($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ") : "غير مسجل",
                                badge: Rules.shortDays(days), badgeColors: Theme.statusColors(days),
                                icon: kind.icon, iconColors: doc.isRecorded ? Theme.statusColors(days) : nil)
                    }
                    .buttonStyle(.plain)
                    Divider().overlay(Theme.border.opacity(0.5))
                }
                if app.can("vehicles.view") {
                    ForEach(vehicles) { vehicle in
                        let days = Day.until(vehicle.license.expiryDate)
                        NavigationLink(value: Route.vehicle(vehicle.id)) {
                            RowView(title: "\(vehicle.make) \(vehicle.model)".trimmingCharacters(in: .whitespaces).isEmpty ? "مركبة" : "\(vehicle.make) \(vehicle.model)",
                                    subtitle: "رقم اللوحة: \(vehicle.plate)", badge: Rules.shortDays(days), badgeColors: Theme.statusColors(days),
                                    icon: "car.fill", iconColors: Theme.statusColors(days))
                        }
                        .buttonStyle(.plain)
                        Divider().overlay(Theme.border.opacity(0.5))
                    }
                    if app.can("vehicles.add") {
                        NavigationLink(value: Route.vehicleForm(nil, owner: person.id)) {
                            RowView(title: "إضافة مركبة", icon: "plus", arrow: false)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            InfoSection(title: "البيانات الشخصية", icon: "person", rows: [
                ("الاسم الأول", person.firstName, nil), ("الاسم الثاني", person.secondName, nil),
                ("الاسم الثالث", person.thirdName, nil), ("اسم العائلة", person.lastName, nil),
                ("الجنسية", person.nationality, nil), ("الجنس", person.gender, nil),
                ("اسم الكفيل", Rules.showsSponsor(person.nationality, person.sponsor) ? person.sponsor : "", nil),
                ("المهنة", person.occupation, nil),
                ("تاريخ الميلاد", person.birthDate ?? "", nil), ("فصيلة الدم", person.bloodType, nil),
                ("الهاتف", person.phone, nil), ("البريد الإلكتروني", person.email, nil),
            ])
            InfoSection(title: "العنوان", icon: "house", rows: [
                ("المحافظة", person.governorate, nil), ("المنطقة", person.area, nil), ("القطعة", person.block, nil),
                ("الشارع", person.street, nil), ("الجادة", person.avenue, nil), ("القسيمة", person.plot, nil),
                ("الدور", person.floor, nil), ("الوحدة", person.unit, nil), ("نوع السكن", person.housingType, nil),
                ("الرقم الآلي", person.paci, nil), ("العنوان الكامل", person.address, nil),
            ])
            if !person.notes.isEmpty {
                InfoSection(title: "ملاحظات", icon: "note.text", rows: [("", person.notes, nil)])
            }
            if app.can("persons.delete") {
                BigButton(title: "حذف الشخص", icon: "trash", kind: .danger) {
                    if vehicles.isEmpty { confirmDelete = true } else { app.alertText = "احذف مركبات هذا الشخص أولاً، أو انقلها لمالك آخر." }
                }
            }
        }
        .padding()
    }
}

struct DocumentDetailView: View {
    @EnvironmentObject var app: AppState
    let kind: DocKind
    let personId: Int

    var body: some View {
        ScrollView {
            if let person = app.snapshot.person(personId) {
                let doc = person.doc(kind)
                let (status, colors) = docStatus(doc)
                VStack(alignment: .leading, spacing: 16) {
                    CardBox(padding: 16) {
                        VStack(spacing: 10) {
                            IconDot(icon: kind.icon, color: colors.0, soft: colors.1, size: 54)
                            VStack(alignment: .center, spacing: 6) {
                                Text(kind.title).font(.system(size: 13)).foregroundStyle(Theme.muted)
                                Text(person.fullName).font(.system(size: 19, weight: .bold)).foregroundStyle(Theme.text)
                                    .multilineTextAlignment(.center)
                                if doc.isRecorded { Chip(text: status, colors: colors) } else { Chip(text: "غير مسجل") }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    InfoSection(title: "بيانات \(kind.title)", icon: kind.icon, rows: docRows(kind, doc) +
                        (kind == .civilCard ? [("المهنة", person.occupation, nil)] : []) +
                        (kind == .civilCard && Rules.showsSponsor(person.nationality, person.sponsor) ? [("اسم الكفيل", person.sponsor, nil)] : []))
                    if app.can("persons.edit") {
                        NavigationLink(value: Route.docForm(kind, personId)) {
                            Label(doc.isRecorded ? "تعديل \(kind.title)" : "إضافة \(kind.title)", systemImage: "square.and.pencil")
                                .font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.onAccent)
                                .frame(maxWidth: .infinity).padding(14).background(Theme.accent)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    if kind != .civilCard {
                        NavigationLink(value: Route.person(personId)) {
                            RowView(title: "صفحة البطاقة المدنية", subtitle: person.civilId, avatar: Rules.initials(person.fullName))
                                .background(Theme.card).clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    ContactButtons(phone: person.phone)
                }
                .padding()
            } else {
                LoadingState()
            }
        }
        .screenBackground()
        .refreshable { app.reload() }
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: forms

enum ImageTools {
    /// Scales a picked photo down and returns JPEG data, small enough for the database.
    static func jpeg(_ data: Data, maxSide: CGFloat = 900) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        return jpeg(image, maxSide: maxSide)
    }

    static func jpeg(_ image: UIImage, maxSide: CGFloat = 900) -> Data? {
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        let resized = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return resized.jpegData(compressionQuality: 0.8)
    }
}

struct FormSection<Content: View>: View {
    let title: String
    var icon: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: title, icon: icon)
            CardBox { VStack(spacing: 12) { content } }
        }
    }
}

struct DocFields: View {
    let kind: DocKind
    @Binding var doc: Doc

    var body: some View {
        TextInput(label: kind.numberLabel, text: $doc.number, keyboard: kind == .passport ? .asciiCapable : .numbersAndPunctuation, ltr: true)
        if kind == .drivingLicense {
            ChoiceInput(label: "نوع الرخصة", value: $doc.licenseType, options: Lists.drivingLicenseTypes)
        }
        DateInput(label: "تاريخ الإصدار", iso: $doc.issueDate)
        DateInput(label: "تاريخ الانتهاء", iso: $doc.expiryDate)
        if kind == .passport {
            ChoiceInput(label: "دولة الإصدار", value: $doc.issuingCountry, options: Lists.countries)
            ChoiceInput(label: "مكان الإصدار", value: $doc.issuePlace, options: Lists.passportIssuePlaces)
        } else {
            ChoiceInput(label: "جهة الإصدار", value: $doc.issuingAuthority, options: Lists.issuingAuthorities)
        }
        ChoiceInput(label: "الحالة", value: $doc.status, options: Lists.documentStatus, freeText: false)
            .onChange(of: doc.expiryDate) { expiry in doc.status = Rules.liveStatus(expiry: expiry, current: doc.status) }
    }
}

struct PersonFormView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let personId: Int?
    @State private var person = Person()
    @State private var ready = false
    @State private var photoItem: PhotosPickerItem?
    @State private var photoChange: Store.PhotoChange = .same
    @State private var preview: UIImage?
    @State private var showScanner = false
    @State private var passportRead = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                photoSection
                if passportRead {
                    FormSection(title: DocKind.passport.title, icon: DocKind.passport.icon) {
                        DocFields(kind: .passport, doc: $person.passport)
                    }
                }
                FormSection(title: "البيانات الأساسية", icon: "person") {
                    TextInput(label: "الرقم المدني *", text: $person.civilId, keyboard: .numberPad, ltr: true)
                    HStack(spacing: 10) {
                        TextInput(label: "الأول *", text: $person.firstName)
                        TextInput(label: "الثاني", text: $person.secondName)
                    }
                    HStack(spacing: 10) {
                        TextInput(label: "الثالث", text: $person.thirdName)
                        TextInput(label: "العائلة", text: $person.lastName)
                    }
                    TextInput(label: "الاسم الكامل (اختياري)", text: $person.fullName)
                    ChoiceInput(label: "الجنسية", value: $person.nationality, options: Lists.nationalities)
                    if Rules.showsSponsor(person.nationality, person.sponsor) {
                        TextInput(label: "اسم الكفيل", text: $person.sponsor)
                    }
                    TextInput(label: "المهنة", text: $person.occupation)
                    ChoiceInput(label: "الجنس", value: $person.gender, options: Lists.genders, freeText: false)
                    DateInput(label: "تاريخ الميلاد", iso: $person.birthDate)
                    ChoiceInput(label: "فصيلة الدم", value: $person.bloodType, options: Lists.bloodTypes, freeText: false)
                }
                FormSection(title: "التواصل", icon: "phone") {
                    TextInput(label: "الهاتف", text: $person.phone, keyboard: .phonePad, ltr: true)
                    TextInput(label: "البريد الإلكتروني", text: $person.email, keyboard: .emailAddress, ltr: true)
                }
                FormSection(title: DocKind.civilCard.title, icon: DocKind.civilCard.icon) {
                    DocFields(kind: .civilCard, doc: $person.civilCard)
                }
                FormSection(title: "العنوان", icon: "house") {
                    ChoiceInput(label: "المنطقة", value: $person.area, options: Lists.kuwaitAreas, resolver: { text in
                        let (area, gov) = Catalog.resolveArea(text)
                        if !gov.isEmpty { person.governorate = gov }
                        return area.isEmpty ? text : area
                    })
                    ChoiceInput(label: "المحافظة", value: $person.governorate, options: Lists.areasByGovernorate.map(\.0))
                    HStack(spacing: 10) {
                        TextInput(label: "القطعة", text: $person.block, keyboard: .numbersAndPunctuation)
                        TextInput(label: "الشارع", text: $person.street)
                    }
                    HStack(spacing: 10) {
                        TextInput(label: "الجادة", text: $person.avenue)
                        TextInput(label: "القسيمة / المنزل", text: $person.plot)
                    }
                    HStack(spacing: 10) {
                        TextInput(label: "الدور", text: $person.floor)
                        TextInput(label: "الوحدة", text: $person.unit)
                    }
                    ChoiceInput(label: "نوع السكن", value: $person.housingType, options: Lists.housingTypes)
                    TextInput(label: "الرقم الآلي للعنوان", text: $person.paci, keyboard: .numberPad, ltr: true)
                }
                FormSection(title: "ملاحظات", icon: "note.text") {
                    MultilineInput(label: "ملاحظات", text: $person.notes)
                }
                BigButton(title: "حفظ", icon: "checkmark") { save() }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle(personId == nil ? "إضافة شخص" : "تعديل شخص")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) { Button("حفظ") { save() } }
        }
        .onAppear {
            guard !ready else { return }
            ready = true
            if let personId, let existing = app.snapshot.person(personId) { person = existing }
        }
        .onChange(of: photoItem) { item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let jpeg = ImageTools.jpeg(data) {
                    photoChange = .set(jpeg)
                    preview = UIImage(data: jpeg)
                }
            }
        }
        .sheet(isPresented: $showScanner) {
            CardScannerView { result in apply(result) }
        }
    }

    private var photoSection: some View {
        CardBox(padding: 16) {
            HStack(spacing: 14) {
                Group {
                    if let preview {
                        Image(uiImage: preview).resizable().scaledToFill().frame(width: 80, height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else if case .remove = photoChange {
                        Avatar(text: Rules.initials(person.fullName.isEmpty ? person.firstName : person.fullName), size: 80)
                    } else if let personId {
                        PersonPhoto(personId: personId, name: person.fullName, size: 80)
                    } else {
                        Avatar(text: "+", size: 80)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Button { showScanner = true } label: {
                        Label("قراءة البطاقة أو الجواز بالكاميرا", systemImage: "camera.viewfinder").font(.system(size: 15, weight: .semibold))
                    }
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("اختيار صورة شخصية", systemImage: "photo").font(.system(size: 15))
                    }
                    if preview != nil || personId != nil {
                        Button(role: .destructive) { photoChange = .remove; preview = nil } label: {
                            Label("إزالة الصورة", systemImage: "trash").font(.system(size: 14))
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func apply(_ result: ScanResult) {
        func set(_ value: String, _ target: inout String) { if !value.isEmpty { target = value } }
        set(result.civilId, &person.civilId)
        set(result.firstName, &person.firstName)
        set(result.secondName, &person.secondName)
        set(result.thirdName, &person.thirdName)
        set(result.lastName, &person.lastName)
        set(result.fullName, &person.fullName)
        set(result.nationality, &person.nationality)
        set(result.sponsor, &person.sponsor)
        set(result.occupation, &person.occupation)
        set(result.floor, &person.floor)
        set(result.unit, &person.unit)
        set(result.housingType, &person.housingType)
        set(result.gender, &person.gender)
        set(result.bloodType, &person.bloodType)
        set(result.cardNumber, &person.civilCard.number)
        if let birth = result.birthDate { person.birthDate = birth }
        if let expiry = result.expiryDate {
            person.civilCard.expiryDate = expiry
            person.civilCard.status = Rules.liveStatus(expiry: expiry, current: person.civilCard.status)
        }
        if !result.area.isEmpty {
            let (area, gov) = Catalog.resolveArea(result.area)
            person.area = area.isEmpty ? result.area : area
            if !gov.isEmpty { person.governorate = gov }
        }
        set(result.block, &person.block)
        set(result.street, &person.street)
        set(result.plot, &person.plot)
        set(result.paci, &person.paci)
        if let face = result.face, let jpeg = ImageTools.jpeg(face) {
            photoChange = .set(jpeg)
            preview = UIImage(data: jpeg)
        }
        if let page = result.passport {
            person.passport.apply(page)
            passportRead = true
        }
        app.flash(result.passport != nil && result.cardNumber.isEmpty ? "تمت قراءة الجواز، راجع البيانات قبل الحفظ" : "تمت قراءة البطاقة، راجع البيانات قبل الحفظ")
    }

    private func save() {
        let input = person
        let photo = photoChange
        let documents: [DocKind] = passportRead ? [.civilCard, .passport] : [.civilCard]
        app.run({ try await Store.savePerson(input, documents: documents, photo: photo) }) { newId in
            app.changed()
            app.flash("تم الحفظ")
            if personId == nil {
                dismiss()
                app.path.append(Route.person(newId))
            } else {
                dismiss()
            }
        }
    }
}

struct DocumentFormView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let kind: DocKind
    let personId: Int
    @State private var doc = Doc()
    @State private var ready = false
    @State private var showScanner = false
    @State private var person: Person?   // set when the reading filled empty personal details
    @State private var warnings: [String] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let person = app.snapshot.person(personId) {
                    Text(person.fullName).font(.system(size: 18, weight: .bold)).foregroundStyle(Theme.text)
                }
                if kind == .passport {
                    BigButton(title: "قراءة الجواز بالكاميرا", icon: "camera.viewfinder", kind: .secondary) { showScanner = true }
                }
                ForEach(warnings, id: \.self) { note in
                    Label(note, systemImage: "exclamationmark.triangle").font(.system(size: 13)).foregroundStyle(Theme.warning)
                }
                FormSection(title: kind.title, icon: kind.icon) { DocFields(kind: kind, doc: $doc) }
                BigButton(title: "حفظ", icon: "checkmark") { save() }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("حفظ") { save() } } }
        .onAppear {
            guard !ready else { return }
            ready = true
            if let person = app.snapshot.person(personId) { doc = person.doc(kind) }
            if doc.status.isEmpty { doc.status = "ساري" }
        }
        .sheet(isPresented: $showScanner) {
            CardScannerView(passport: true) { result in apply(result) }
        }
    }

    /// Passport fields from the reading; the person's nationality, gender and birth date only where they are empty.
    private func apply(_ result: ScanResult) {
        guard let page = result.passport else { return }
        doc.apply(page)
        var notes = page.notes
        if var owner = app.snapshot.person(personId) {
            var changed = false
            if owner.nationality.isEmpty, !page.nationality.isEmpty { owner.nationality = page.nationality; changed = true }
            else if !page.nationality.isEmpty, Rules.normalize(owner.nationality) != Rules.normalize(page.nationality) {
                notes.append("الجنسية في الجواز «\(page.nationality)» تختلف عن المسجلة «\(owner.nationality)»: ما غيّرتها")
            }
            if owner.gender.isEmpty, !page.gender.isEmpty { owner.gender = page.gender; changed = true }
            if owner.birthDate == nil, let birth = page.birthDate { owner.birthDate = birth; changed = true }
            else if let birth = page.birthDate, let saved = owner.birthDate, birth != saved {
                notes.append("تاريخ الميلاد في الجواز \(birth) يختلف عن المسجل \(saved): ما غيّرته")
            }
            if changed {
                person = owner
                notes.append("سيتم أيضاً حفظ البيانات الشخصية الفارغة من الجواز (الجنسية / الجنس / تاريخ الميلاد)")
            }
        }
        warnings = notes
        app.flash("تمت قراءة الجواز، راجع البيانات قبل الحفظ")
    }

    private func save() {
        let value = doc
        if kind == .passport, var owner = person {
            owner.passport = value
            app.run({ try await Store.savePerson(owner, documents: [.passport], photo: .same) }) { _ in
                app.changed()
                app.flash("تم الحفظ")
                dismiss()
            }
            return
        }
        app.run({ try await Store.updateDocument(personId: personId, kind: kind, doc: value) }) { _ in
            app.changed()
            app.flash("تم الحفظ")
            dismiss()
        }
    }
}
