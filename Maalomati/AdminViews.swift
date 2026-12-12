import SwiftUI

// MARK: users

struct UsersView: View {
    @EnvironmentObject var app: AppState
    @State private var users: [AppUser] = []
    @State private var loaded = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if !loaded { ProgressView().tint(Theme.accentText).frame(maxWidth: .infinity).padding() }
                CardBox(padding: 0) {
                    if loaded && users.isEmpty { EmptyNote(text: "لا يوجد مستخدمون") }
                    ForEach(users) { user in
                        let row = RowView(title: user.fullName.isEmpty ? user.username : user.fullName,
                                          subtitle: "\(user.username) · \(user.roleName)",
                                          badge: user.isActive ? "" : "معطّل", badgeColors: (Theme.danger, Theme.dangerSoft),
                                          avatar: Rules.initials(user.fullName.isEmpty ? user.username : user.fullName),
                                          arrow: app.can("users.edit"))
                        if app.can("users.edit") {
                            NavigationLink(value: Route.userForm(user)) { row }.buttonStyle(.plain)
                        } else {
                            row
                        }
                        if user.id != users.last?.id { Divider().overlay(Theme.border.opacity(0.5)) }
                    }
                }
            }
            .padding()
        }
        .screenBackground()
        .refreshable { await load() }
        .task(id: app.dataVersion) { await load() }
        .navigationTitle("المستخدمون")
        .toolbar {
            if app.can("users.add") {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink(value: Route.userForm(nil)) { Image(systemName: "plus") }
                }
            }
        }
    }

    private func load() async {
        do {
            users = try await Store.listUsers()
        } catch {
            app.show(error)
        }
        loaded = true
    }
}

struct UserFormView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let user: AppUser?
    @State private var draft = AppUser()
    @State private var password = ""
    @State private var roles: [Role] = []
    @State private var ready = false
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                FormSection(title: "بيانات المستخدم", icon: "person.crop.circle") {
                    TextInput(label: "اسم المستخدم *", text: $draft.username, ltr: true)
                    TextInput(label: "الاسم الكامل *", text: $draft.fullName)
                    TextInput(label: "البريد الإلكتروني", text: $draft.email, keyboard: .emailAddress, ltr: true)
                    TextInput(label: user == nil ? "كلمة المرور *" : "كلمة مرور جديدة (اتركها فارغة للإبقاء)", text: $password, ltr: true, secure: true)
                    FieldBox(label: "الدور *") {
                        Picker("الدور", selection: $draft.roleId) {
                            Text("اختر الدور").tag(0)
                            ForEach(roles) { role in Text(role.name).tag(role.id) }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    SwitchInput(label: "الحساب مفعّل", isOn: $draft.isActive)
                }
                BigButton(title: "حفظ", icon: "checkmark") { save() }
                if let user, app.can("users.delete"), user.id != app.user?.id {
                    BigButton(title: "حذف المستخدم", icon: "trash", kind: .danger) { confirmDelete = true }
                }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle(user == nil ? "إضافة مستخدم" : "تعديل مستخدم")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard !ready else { return }
            ready = true
            if let user { draft = user }
            roles = (try? await Store.listRoles()) ?? []
        }
        .confirmationDialog("حذف هذا المستخدم؟", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("حذف", role: .destructive) {
                guard let user else { return }
                let current = app.user?.id ?? 0
                app.run({ try await Store.deleteUser(user, currentUserId: current) }) { _ in
                    app.dataVersion += 1
                    app.flash("تم الحذف")
                    dismiss()
                }
            }
            Button("إلغاء", role: .cancel) {}
        }
    }

    private func save() {
        let value = draft
        let pass = password
        app.run({ try await Store.saveUser(value, password: pass) }) { _ in
            app.dataVersion += 1
            app.flash("تم الحفظ")
            dismiss()
        }
    }
}

// MARK: roles

struct RolesView: View {
    @EnvironmentObject var app: AppState
    @State private var roles: [Role] = []
    @State private var loaded = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if !loaded { ProgressView().tint(Theme.accentText).frame(maxWidth: .infinity).padding() }
                CardBox(padding: 0) {
                    ForEach(roles) { role in
                        let row = RowView(title: role.name,
                                          subtitle: "\(role.permissions.count) صلاحية · \(role.usersCount) مستخدم",
                                          badge: role.isSystem ? "نظام" : "", icon: "checkmark.shield", arrow: app.can("roles.edit"))
                        if app.can("roles.edit") {
                            NavigationLink(value: Route.roleForm(role)) { row }.buttonStyle(.plain)
                        } else {
                            row
                        }
                        if role.id != roles.last?.id { Divider().overlay(Theme.border.opacity(0.5)) }
                    }
                }
            }
            .padding()
        }
        .screenBackground()
        .refreshable { await load() }
        .task(id: app.dataVersion) { await load() }
        .navigationTitle("الأدوار والصلاحيات")
        .toolbar {
            if app.can("roles.edit") {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink(value: Route.roleForm(nil)) { Image(systemName: "plus") }
                }
            }
        }
    }

    private func load() async {
        do { roles = try await Store.listRoles() } catch { app.show(error) }
        loaded = true
    }
}

struct RoleFormView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let role: Role?
    @State private var draft = Role()
    @State private var ready = false
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                FormSection(title: "الدور", icon: "checkmark.shield") {
                    TextInput(label: "اسم الدور *", text: $draft.name)
                    TextInput(label: "الوصف", text: $draft.description)
                }
                FormSection(title: "الصلاحيات", icon: "key") {
                    HStack {
                        Button("تحديد الكل") { draft.permissions = Lists.permissions.map(\.0) }
                        Spacer()
                        Button("إلغاء الكل") { draft.permissions = [] }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    ForEach(Lists.permissions, id: \.0) { code, label in
                        SwitchInput(label: label, isOn: Binding(
                            get: { draft.permissions.contains(code) },
                            set: { on in
                                if on {
                                    if !draft.permissions.contains(code) { draft.permissions.append(code) }
                                } else {
                                    draft.permissions.removeAll { $0 == code }
                                }
                            }
                        ))
                    }
                }
                BigButton(title: "حفظ", icon: "checkmark") { save() }
                if let role, !role.isSystem {
                    BigButton(title: "حذف الدور", icon: "trash", kind: .danger) { confirmDelete = true }
                }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle(role == nil ? "إضافة دور" : "تعديل دور")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !ready else { return }
            ready = true
            if let role { draft = role }
        }
        .confirmationDialog("حذف هذا الدور؟", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("حذف", role: .destructive) {
                let value = draft
                app.run({ try await Store.deleteRole(value) }) { _ in
                    app.dataVersion += 1
                    app.flash("تم الحذف")
                    dismiss()
                }
            }
            Button("إلغاء", role: .cancel) {}
        }
    }

    private func save() {
        let value = draft
        let editsOwnRole = value.id != 0 && value.id == app.user?.roleId
        app.run({ try await Store.saveRole(value) }) { _ in
            if editsOwnRole { app.user?.permissions = value.permissions }
            app.dataVersion += 1
            app.flash("تم الحفظ")
            dismiss()
        }
    }
}

// MARK: settings

struct SettingsView: View {
    @EnvironmentObject var app: AppState
    @AppStorage("alert_days") private var alertDays = 30
    @State private var values: [String: String] = [:]
    @State private var original: [String: String] = [:]
    @State private var loaded = false
    @State private var confirmForget = false

    private func text(_ key: String) -> Binding<String> {
        Binding(get: { values[key] ?? "" }, set: { values[key] = $0 })
    }

    private func flag(_ key: String) -> Binding<Bool> {
        Binding(get: { (values[key] ?? "0") == "1" }, set: { values[key] = $0 ? "1" : "0" })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !loaded { ProgressView().tint(Theme.accentText).frame(maxWidth: .infinity).padding() }
                if loaded {
                    FormSection(title: "التنبيهات", icon: "bell") {
                        TextInput(label: "التنبيه قبل الانتهاء بـ (يوم)", text: text("notification_days_before"), keyboard: .numberPad, ltr: true)
                        SwitchInput(label: "الإرسال التلقائي (من اللابتوب)", isOn: flag("auto_notifications_enabled"))
                        TextInput(label: "فترة الفحص التلقائي (دقيقة)", text: text("auto_notification_interval_minutes"), keyboard: .numberPad, ltr: true)
                    }
                    FormSection(title: "واتساب", icon: "message") {
                        SwitchInput(label: "تفعيل واتساب", isOn: flag("whatsapp_enabled"))
                        TextInput(label: "أرقام المستلمين (افصل بفاصلة)", text: text("whatsapp_recipients"), keyboard: .phonePad, ltr: true)
                        FieldBox(label: "طريقة الإرسال") {
                            Picker("", selection: text("whatsapp_delivery_mode")) {
                                Text("المتصفح").tag("browser")
                                Text("واجهة واتساب السحابية").tag("cloud_api")
                            }
                            .pickerStyle(.segmented)
                        }
                        TextInput(label: "رمز الوصول (Token)", text: text("whatsapp_api_token"), ltr: true, secure: true)
                        TextInput(label: "معرّف حساب الأعمال", text: text("whatsapp_business_account_id"), ltr: true)
                        TextInput(label: "معرّف رقم الهاتف", text: text("whatsapp_phone_number_id"), ltr: true)
                        TextInput(label: "اسم القالب", text: text("whatsapp_template_name"), ltr: true)
                        TextInput(label: "لغة القالب", text: text("whatsapp_template_language"), ltr: true)
                        TextInput(label: "متغيرات القالب", text: text("whatsapp_template_variables"), ltr: true)
                    }
                    FormSection(title: "البريد الإلكتروني", icon: "envelope") {
                        SwitchInput(label: "تفعيل البريد", isOn: flag("email_enabled"))
                        TextInput(label: "خادم SMTP", text: text("smtp_host"), keyboard: .URL, ltr: true)
                        TextInput(label: "المنفذ", text: text("smtp_port"), keyboard: .numberPad, ltr: true)
                        TextInput(label: "اسم المستخدم", text: text("smtp_username"), ltr: true)
                        TextInput(label: "كلمة المرور", text: text("smtp_password"), ltr: true, secure: true)
                        TextInput(label: "بريد المرسل", text: text("smtp_from_email"), keyboard: .emailAddress, ltr: true)
                        TextInput(label: "المستلمون (افصل بفاصلة)", text: text("notification_recipients"), keyboard: .emailAddress, ltr: true)
                        SwitchInput(label: "استخدام TLS", isOn: flag("smtp_use_tls"))
                    }
                    BigButton(title: "حفظ الإعدادات", icon: "checkmark") { save() }
                }

                SectionTitle(title: "التشفير", icon: "lock")
                CardBox {
                    VStack(alignment: .leading, spacing: 10) {
                        switch app.cryptoState {
                        case .off:
                            Label("البيانات غير مشفّرة على السيرفر", systemImage: "lock.open").foregroundStyle(Theme.warning)
                            Text("تفعيل التشفير يتم من برنامج اللابتوب.").font(.system(size: 13)).foregroundStyle(Theme.muted)
                        case .unlocked, .locked:
                            Label("البيانات مشفّرة، والمفتاح محفوظ على هذا الجهاز", systemImage: "lock.fill").foregroundStyle(Theme.success)
                            BigButton(title: "نسيان مفتاح التشفير على هذا الجهاز", icon: "key", kind: .danger) { confirmForget = true }
                        }
                    }
                }
                InfoSection(title: "عن التطبيق", icon: "info.circle", rows: [("الاسم", AppInfo.name, nil), ("الإصدار", AppInfo.version, nil)])
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle("الإعدادات")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .confirmationDialog("نسيان مفتاح التشفير؟", isPresented: $confirmForget, titleVisibility: .visible) {
            Button("نسيان المفتاح", role: .destructive) {
                Keychain.set("data_key", nil)
                Vault.key = nil
                app.cryptoState = .locked
                app.user = nil
                app.snapshot = Snapshot()
                app.path = NavigationPath()
                app.phase = .locked
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("ستحتاج كلمة التشفير لفتح البيانات مرة ثانية.")
        }
    }

    private func load() async {
        do {
            let data = try await Store.settings()
            values = data
            original = data
            if let days = Int(data["notification_days_before"] ?? ""), days > 0 { alertDays = days }
        } catch {
            app.show(error)
        }
        loaded = true
    }

    private func save() {
        let changed = values.filter { original[$0.key] != $0.value && !$0.key.hasPrefix("_") }
        if let days = Int(values["notification_days_before"] ?? ""), days < 1 || days > 365 {
            app.alertText = "عدد أيام التنبيه يجب أن يكون بين 1 و 365."
            return
        }
        guard !changed.isEmpty else {
            app.flash("لا توجد تغييرات")
            return
        }
        app.run({ try await Store.saveSettings(changed) }) { _ in
            original = values
            if let days = Int(values["notification_days_before"] ?? ""), days > 0 { alertDays = days }
            app.flash("تم حفظ الإعدادات")
        }
    }
}

// MARK: server connection

struct ServerView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let firstRun: Bool
    @State private var url = Keychain.get("server_url") ?? ""
    @State private var password = Keychain.get("server_password") ?? ""
    @State private var counts: [(String, Int)] = []
    @State private var testing = false
    @State private var testMessage = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if firstRun { BrandHeader().frame(maxWidth: .infinity) }
                CardBox(padding: 16) {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("الاتصال بقاعدة البيانات", systemImage: "server.rack").font(.headline).foregroundStyle(Theme.accentText)
                        Text("من Supabase افتح Connect ثم Session pooler وانسخ الرابط. اكتب كلمة مرور قاعدة البيانات في خانتها. تُحفظ البيانات في سلسلة مفاتيح الآيفون فقط.")
                            .font(.system(size: 13)).foregroundStyle(Theme.muted)
                        FieldBox(label: "رابط الاتصال") {
                            TextField("postgresql://…", text: $url, axis: .vertical)
                                .lineLimit(2...4).font(.system(size: 14, design: .monospaced))
                                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                                .foregroundStyle(Theme.text)
                        }
                        .modifier(LTR())
                        HStack {
                            Spacer()
                            Button {
                                if let pasted = UIPasteboard.general.string { url = pasted.trimmingCharacters(in: .whitespacesAndNewlines) }
                            } label: { Label("لصق", systemImage: "doc.on.clipboard").font(.system(size: 14)) }
                        }
                        TextInput(label: "كلمة مرور قاعدة البيانات", text: $password, ltr: true, secure: true)
                        if !testMessage.isEmpty {
                            Text(testMessage).font(.system(size: 13)).foregroundStyle(counts.isEmpty ? Theme.danger : Theme.success)
                        }
                        if !counts.isEmpty {
                            HStack {
                                ForEach(counts, id: \.0) { label, count in
                                    Chip(text: "\(count) \(label)", colors: (Theme.accentText, Theme.soft))
                                }
                            }
                        }
                        BigButton(title: testing ? "جارٍ الفحص…" : "فحص الاتصال", icon: "bolt.horizontal", kind: .secondary) { test() }
                            .disabled(testing)
                        BigButton(title: "حفظ والاتصال", icon: "checkmark") { saveAndConnect() }
                    }
                }
                if !firstRun {
                    BigButton(title: "مسح بيانات الاتصال من هذا الجهاز", icon: "trash", kind: .danger) {
                        Keychain.set("server_url", nil)
                        Keychain.set("server_password", nil)
                        Keychain.set("data_key", nil)
                        Vault.key = nil
                        app.user = nil
                        app.path = NavigationPath()
                        app.phase = .setup
                        dismiss()
                    }
                }
            }
            .padding()
        }
        .screenBackground()
        .navigationTitle("السيرفر")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !firstRun || app.phase == .failed {
                ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } }
            }
        }
    }

    private func test() {
        testing = true
        testMessage = ""
        counts = []
        let rawURL = url
        let pass = password
        Task {
            do {
                let config = try ServerConfig.parse(url: rawURL, password: pass)
                let probe = Database()
                await probe.configure(config)
                let result = try await Store.serverCounts(using: probe)
                await probe.close()
                counts = result
                testMessage = "الاتصال ناجح ✓"
            } catch {
                testMessage = "تعذر الاتصال: " + error.localizedDescription
            }
            testing = false
        }
    }

    private func saveAndConnect() {
        do {
            _ = try ServerConfig.parse(url: url, password: password)
        } catch {
            app.show(error)
            return
        }
        Keychain.set("server_url", url.trimmingCharacters(in: .whitespacesAndNewlines))
        Keychain.set("server_password", password)
        let savedURL = url
        let savedPassword = password
        dismiss()
        app.user = nil
        app.path = NavigationPath()
        app.connect(url: savedURL, password: savedPassword)
    }
}
