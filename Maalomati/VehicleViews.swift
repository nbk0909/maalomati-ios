import SwiftUI

func vehicleTitle(_ vehicle: Vehicle) -> String {
    let title = "\(vehicle.make) \(vehicle.model)".trimmingCharacters(in: .whitespaces)
    return title.isEmpty ? "مركبة" : title
}

struct VehiclesView: View {
    @EnvironmentObject var app: AppState
    @State private var search = ""

    var body: some View {
        let snapshot = app.snapshot
        let shown = snapshot.vehicles.filter { v in
            Rules.matches(search, v.plate, v.make, v.model, v.chassis, v.license.number, snapshot.person(v.ownerId)?.fullName ?? "")
        }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                SearchBox(hint: "بحث برقم اللوحة أو الشركة أو المالك…", text: $search)
                LoadingState()
                Text("\(shown.count) مركبة").font(.system(size: 13)).foregroundStyle(Theme.muted)
                CardBox(padding: 0) {
                    if shown.isEmpty && app.loaded { EmptyNote(text: "لا توجد مركبات") }
                    ForEach(shown) { vehicle in
                        let days = Day.until(vehicle.license.expiryDate)
                        NavigationLink(value: Route.vehicle(vehicle.id)) {
                            RowView(title: vehicleTitle(vehicle),
                                    subtitle: "\(vehicle.plate) · \(snapshot.person(vehicle.ownerId)?.fullName ?? "")",
                                    badge: Rules.shortDays(days), badgeColors: Theme.statusColors(days),
                                    icon: "car.fill", iconColors: Theme.statusColors(days))
                        }
                        .buttonStyle(.plain)
                        if vehicle.id != shown.last?.id { Divider().overlay(Theme.border.opacity(0.5)) }
                    }
                }
            }
            .padding()
        }
        .screenBackground()
        .refreshable { app.reload() }
        .navigationTitle("رخص المركبات")
        .toolbar {
            if app.can("vehicles.add") {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink(value: Route.vehicleForm(nil, owner: nil)) { Image(systemName: "plus") }
                }
            }
        }
    }
}

struct VehicleDetailView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let vehicleId: Int
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            if let vehicle = app.snapshot.vehicle(vehicleId) {
                let owner = app.snapshot.person(vehicle.ownerId)
                let license = vehicle.license
                let days = Day.until(license.expiryDate)
                let colors = Theme.statusColors(days)
                let insuranceDays = Day.until(vehicle.insuranceExpiry)
                VStack(alignment: .leading, spacing: 16) {
                    CardBox(padding: 16) {
                        VStack(spacing: 10) {
                            IconDot(icon: "car.fill", color: colors.0, soft: colors.1, size: 56)
                            VStack(alignment: .center, spacing: 6) {
                                Text(vehicleTitle(vehicle)).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.text)
                                    .multilineTextAlignment(.center)
                                Text(vehicle.plate).font(.system(size: 18, weight: .semibold, design: .monospaced)).foregroundStyle(Theme.accentText)
                                if license.expiryDate != nil {
                                    Chip(text: [Rules.status(expiry: license.expiryDate, current: license.status), Rules.daysText(days)]
                                        .filter { !$0.isEmpty }.joined(separator: " · "), colors: colors)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    InfoSection(title: "رخصة المركبة", icon: "doc.text", rows: [
                        ("رقم الرخصة", license.number, nil), ("نوع التسجيل", license.registrationType, nil),
                        ("تاريخ الإصدار", license.issueDate ?? "", nil), ("تاريخ الانتهاء", license.expiryDate ?? "", nil),
                        ("المتبقي", Rules.daysText(days), days == nil ? nil : colors.0), ("جهة الإصدار", license.issuingAuthority, nil),
                    ])
                    InfoSection(title: "بيانات المركبة", icon: "car", rows: [
                        ("رقم اللوحة", vehicle.plate, nil), ("الشركة", vehicle.make, nil), ("الطراز", vehicle.model, nil),
                        ("سنة الصنع", vehicle.year, nil), ("اللون", vehicle.color, nil), ("رقم الشاصي", vehicle.chassis, nil),
                        ("رقم المحرك", vehicle.engine, nil), ("انتهاء التأمين", vehicle.insuranceExpiry ?? "", nil),
                        ("التأمين", Rules.daysText(insuranceDays), insuranceDays == nil ? nil : Theme.statusColors(insuranceDays).0),
                        ("ملاحظات", vehicle.notes, nil),
                    ])
                    if let owner {
                        SectionTitle(title: "المالك", icon: "person")
                        NavigationLink(value: Route.person(owner.id)) {
                            RowView(title: owner.fullName, subtitle: "الرقم المدني: \(owner.civilId)", avatar: Rules.initials(owner.fullName))
                                .background(Theme.card).clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        ContactButtons(phone: owner.phone)
                    }
                    if app.can("vehicles.delete") {
                        BigButton(title: "حذف المركبة", icon: "trash", kind: .danger) { confirmDelete = true }
                    }
                }
                .padding()
            } else {
                LoadingState()
                if app.loaded { EmptyNote(text: "تعذر العثور على المركبة") }
            }
        }
        .screenBackground()
        .refreshable { app.reload() }
        .navigationTitle("رخصة المركبة")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if app.can("vehicles.edit") {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink(value: Route.vehicleForm(vehicleId, owner: nil)) { Text("تعديل") }
                }
            }
        }
        .confirmationDialog("حذف هذه المركبة ورخصتها؟", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("حذف نهائياً", role: .destructive) {
                app.run({ try await Store.deleteVehicle(vehicleId) }) { _ in
                    app.changed()
                    app.flash("تم الحذف")
                    dismiss()
                }
            }
            Button("إلغاء", role: .cancel) {}
        }
    }
}

struct OwnerPicker: View {
    @EnvironmentObject var app: AppState
    @Binding var ownerId: Int
    @State private var open = false
    @State private var search = ""

    var body: some View {
        let owner = app.snapshot.person(ownerId)
        FieldBox(label: "المالك *") {
            Button { open = true } label: {
                HStack {
                    Text(owner.map { "\($0.fullName) · \($0.civilId)" } ?? "اختر المالك")
                        .foregroundStyle(owner == nil ? Theme.muted : Theme.text)
                    Spacer()
                    Image(systemName: "chevron.down").foregroundStyle(Theme.muted)
                }
            }
        }
        .sheet(isPresented: $open) {
            NavigationStack {
                List {
                    let shown = app.snapshot.persons.filter { Rules.matches(search, $0.fullName, $0.civilId) }
                    ForEach(shown) { person in
                        Button {
                            ownerId = person.id
                            open = false
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(person.fullName).foregroundStyle(Theme.text)
                                    Text(person.civilId).font(.system(size: 13)).foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                if person.id == ownerId { Image(systemName: "checkmark").foregroundStyle(Theme.accentText) }
                            }
                        }
                        .listRowBackground(Theme.card)
                    }
                }
                .searchable(text: $search, prompt: "بحث بالاسم أو الرقم المدني")
                .screenBackground()
                .navigationTitle("المالك")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { open = false } } }
            }
            .environment(\.layoutDirection, .rightToLeft)
            .preferredColorScheme(.dark)
        }
    }
}

struct VehicleFormView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let vehicleId: Int?
    let ownerId: Int?
    @State private var vehicle = Vehicle()
    @State private var ready = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                FormSection(title: "المركبة", icon: "car") {
                    OwnerPicker(ownerId: $vehicle.ownerId)
                    TextInput(label: "رقم اللوحة *", text: $vehicle.plate, keyboard: .numbersAndPunctuation, ltr: true)
                    ChoiceInput(label: "الشركة المصنعة", value: $vehicle.make, options: Catalog.makeNames.isEmpty ? Lists.vehicleMakes : Catalog.makeNames,
                                resolver: { text in
                                    let make = Catalog.resolveMake(text)
                                    return make.isEmpty ? text : make
                                })
                    ChoiceInput(label: "الطراز", value: $vehicle.model, options: Catalog.models(for: vehicle.make))
                    HStack(spacing: 10) {
                        TextInput(label: "سنة الصنع", text: $vehicle.year, keyboard: .numberPad, ltr: true)
                        ChoiceInput(label: "اللون", value: $vehicle.color, options: Lists.vehicleColors)
                    }
                    TextInput(label: "رقم الشاصي", text: $vehicle.chassis, keyboard: .asciiCapable, ltr: true)
                    TextInput(label: "رقم المحرك", text: $vehicle.engine, keyboard: .asciiCapable, ltr: true)
                    DateInput(label: "انتهاء التأمين", iso: $vehicle.insuranceExpiry)
                }
                FormSection(title: "رخصة المركبة", icon: "doc.text") {
                    TextInput(label: "رقم الرخصة", text: $vehicle.license.number, keyboard: .numbersAndPunctuation, ltr: true)
                    ChoiceInput(label: "نوع التسجيل", value: $vehicle.license.registrationType, options: Lists.registrationTypes)
                    DateInput(label: "تاريخ الإصدار", iso: $vehicle.license.issueDate)
                    DateInput(label: "تاريخ الانتهاء", iso: $vehicle.license.expiryDate)
                    ChoiceInput(label: "جهة الإصدار", value: $vehicle.license.issuingAuthority, options: Lists.issuingAuthorities)
                }
                FormSection(title: "ملاحظات", icon: "note.text") {
                    MultilineInput(label: "ملاحظات", text: $vehicle.notes)
                }
                BigButton(title: "حفظ", icon: "checkmark") { save() }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle(vehicleId == nil ? "إضافة مركبة" : "تعديل مركبة")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("حفظ") { save() } } }
        .onAppear {
            guard !ready else { return }
            ready = true
            if let vehicleId, let existing = app.snapshot.vehicle(vehicleId) { vehicle = existing }
            if let ownerId, vehicle.ownerId == 0 { vehicle.ownerId = ownerId }
        }
    }

    private func save() {
        let input = vehicle
        app.run({ try await Store.saveVehicle(input) }) { _ in
            app.changed()
            app.flash("تم الحفظ")
            dismiss()
        }
    }
}
