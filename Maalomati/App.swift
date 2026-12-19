import SwiftUI
import UIKit
import LocalAuthentication

enum AppInfo {
    static let name = "معلوماتي"
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }
    static var versionText: String { "\(name) · الإصدار \(version)" }
}

enum Route: Hashable {
    case people
    case docs(DocKind)
    case person(Int)
    case document(DocKind, Int)
    case vehicles
    case vehicle(Int)
    case expiring
    case alerts
    case users
    case roles
    case settings
    case server
    case personForm(Int?)
    case docForm(DocKind, Int)
    case vehicleForm(Int?, owner: Int?)
    case userForm(AppUser?)
    case roleForm(Role?)
}

@MainActor
final class AppState: ObservableObject {
    enum Phase { case starting, setup, connecting, failed, locked, login, home }

    @Published var phase: Phase = .starting
    @Published var message = ""
    @Published var user: AppUser?
    @Published var cryptoState: CryptoState = .off
    @Published var path = NavigationPath()
    @Published var dataVersion = 0
    @Published var alertText: String?
    @Published var toast: String?
    @Published var drawerOpen = false
    @Published var busy = false
    @Published var snapshot = Snapshot()
    @Published var loaded = false
    @Published var loadError: String?

    func can(_ code: String) -> Bool { user?.permissions.contains(code) ?? false }

    func changed() {
        dataVersion += 1
        reload()
    }

    /// Reads all people and vehicles from the server and decrypts them on the device.
    func reload() {
        Task {
            do {
                let fresh = try await Store.snapshot()
                snapshot = fresh
                loaded = true
                loadError = nil
            } catch {
                loadError = error.localizedDescription
                loaded = true
            }
        }
    }

    func show(_ error: Error) { alertText = error.localizedDescription }

    func flash(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if toast == text { toast = nil }
        }
    }

    func open(_ route: Route) {
        drawerOpen = false
        path = NavigationPath()
        path.append(route)
    }

    func start() {
        guard let url = Keychain.get("server_url"), let password = Keychain.get("server_password"), !url.isEmpty else {
            phase = .setup
            return
        }
        connect(url: url, password: password)
    }

    func connect(url: String, password: String) {
        phase = .connecting
        message = "جارٍ الاتصال بالسيرفر…"
        Task {
            do {
                let config = try ServerConfig.parse(url: url, password: password)
                let state = try await Store.connect(config)
                cryptoState = state
                phase = state == .locked ? .locked : .login
                message = state == .off ? "متصل بالسيرفر (اتصال مشفّر)" : "متصل بالسيرفر · البيانات مشفّرة 🔒"
            } catch {
                phase = .failed
                message = "تعذر الاتصال: " + error.localizedDescription
            }
        }
    }

    func logout() {
        user = nil
        snapshot = Snapshot()
        loaded = false
        path = NavigationPath()
        drawerOpen = false
        phase = .login
    }

    /// Runs a task with the busy cover; errors are shown in an alert.
    func run<T>(_ work: @escaping () async throws -> T, then: @escaping (T) -> Void = { _ in }) {
        busy = true
        Task {
            do {
                let result = try await work()
                busy = false
                then(result)
            } catch {
                busy = false
                show(error)
            }
        }
    }
}

@main
struct MaalomatiApp: App {
    @StateObject private var app = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
                .preferredColorScheme(.dark)
                .tint(Theme.accentText)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var app: AppState
    @StateObject private var updates = UpdateCheck()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            switch app.phase {
            case .starting:
                ProgressView().onAppear { app.start() }
            case .setup:
                NavigationStack { ServerView(firstRun: true) }
            case .connecting, .failed:
                ConnectingView()
            case .locked:
                UnlockView()
            case .login:
                LoginView()
            case .home:
                if WebUI.useNative { MainView() } else { WebMainView() }
            }
            if app.busy {
                Color.black.opacity(0.35).ignoresSafeArea()
                ProgressView().controlSize(.large).tint(Theme.accentText)
            }
            if let toast = app.toast {
                VStack {
                    Spacer()
                    Text(toast).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 18).padding(.vertical, 10)
                        .background(Theme.accent).clipShape(Capsule())
                        .padding(.bottom, 40)
                }
                .transition(.opacity)
            }
            VStack {
                UpdateBanner(updates: updates)
                Spacer()
            }
            .animation(.easeInOut, value: updates.newer)
        }
        .onAppear { updates.check(force: true) }
        .onChange(of: scenePhase) { phase in
            if phase == .active { updates.check() }
        }
        .alert("تنبيه", isPresented: Binding(get: { app.alertText != nil }, set: { if !$0 { app.alertText = nil } })) {
            Button("حسناً", role: .cancel) {}
        } message: {
            Text(app.alertText ?? "")
        }
    }
}

struct BrandHeader: View {
    var body: some View {
        VStack(spacing: 10) {
            IconDot(icon: "person.text.rectangle.fill", color: Theme.onAccent, soft: Theme.accent, size: 76)
            Text(AppInfo.name).font(.system(size: 28, weight: .bold)).foregroundStyle(Theme.text)
            Text("الأفراد والوثائق والمركبات").font(.system(size: 14)).foregroundStyle(Theme.muted)
        }
        .padding(.top, 30)
    }
}

struct ConnectingView: View {
    @EnvironmentObject var app: AppState
    @State private var showServer = false

    var body: some View {
        VStack(spacing: 20) {
            BrandHeader()
            if app.phase == .connecting { ProgressView().tint(Theme.accentText) }
            Text(app.message).foregroundStyle(app.phase == .failed ? Theme.danger : Theme.muted)
                .multilineTextAlignment(.center).padding(.horizontal)
            if app.phase == .failed {
                BigButton(title: "إعادة المحاولة", icon: "arrow.clockwise") { app.start() }
                BigButton(title: "إعدادات الاتصال بالسيرفر", icon: "server.rack", kind: .ghost) { showServer = true }
            }
            Spacer()
            Text(AppInfo.versionText).font(.system(size: 12)).foregroundStyle(Theme.muted)
        }
        .padding()
        .sheet(isPresented: $showServer) { NavigationStack { ServerView(firstRun: true) }.environmentObject(app) }
    }
}

struct UnlockView: View {
    @EnvironmentObject var app: AppState
    @State private var passphrase = ""
    @State private var keyText = ""
    @State private var useKey = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                BrandHeader()
                CardBox(padding: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("البيانات مشفّرة", systemImage: "lock.fill").font(.headline).foregroundStyle(Theme.accentText)
                        Picker("", selection: $useKey) {
                            Text("كلمة التشفير").tag(false)
                            Text("مفتاح التشفير").tag(true)
                        }
                        .pickerStyle(.segmented)
                        if useKey {
                            Text("الصق مفتاح التشفير المنسوخ من تطبيق Pythonista أو من برنامج اللابتوب. يُحفظ في سلسلة مفاتيح الآيفون فقط.")
                                .font(.system(size: 14)).foregroundStyle(Theme.muted)
                            TextInput(label: "مفتاح التشفير", text: $keyText, ltr: true, secure: true)
                            HStack {
                                Spacer()
                                Button {
                                    keyText = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                } label: { Label("لصق", systemImage: "doc.on.clipboard").font(.system(size: 14)) }
                            }
                            BigButton(title: "فتح بالمفتاح", icon: "key") { unlockWithKey() }
                        } else {
                            Text("اكتب كلمة التشفير مرة وحدة على هذا الجهاز، ويبقى المفتاح محفوظاً في سلسلة مفاتيح الآيفون.")
                                .font(.system(size: 14)).foregroundStyle(Theme.muted)
                            TextInput(label: "كلمة التشفير", text: $passphrase, ltr: true, secure: true)
                            BigButton(title: "فتح", icon: "lock.open") { unlock() }
                        }
                    }
                }
                Text(app.message).font(.system(size: 13)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            }
            .padding()
        }
    }

    private func opened() {
        app.cryptoState = .unlocked
        app.message = "متصل بالسيرفر · البيانات مشفّرة 🔒"
        app.phase = .login
    }

    private func unlock() {
        let phrase = passphrase
        guard !phrase.isEmpty else { return }
        app.run({ try await Store.unlock(phrase) }) { ok in
            if ok {
                opened()
            } else {
                passphrase = ""
                app.alertText = "كلمة التشفير غير صحيحة. حاول مرة ثانية."
            }
        }
    }

    private func unlockWithKey() {
        let text = keyText
        guard !text.isEmpty else { return }
        app.run({ try await Store.unlock(withKey: text) }) { ok in
            if ok {
                // the key should not stay on the clipboard
                if let clip = UIPasteboard.general.string, clip.trimmingCharacters(in: .whitespacesAndNewlines) == text.trimmingCharacters(in: .whitespacesAndNewlines) {
                    UIPasteboard.general.string = ""
                }
                keyText = ""
                opened()
            } else {
                app.alertText = "المفتاح غير صحيح أو ناقص. انسخه مرة ثانية كاملاً."
            }
        }
    }
}

struct LoginView: View {
    @EnvironmentObject var app: AppState
    @State private var username = Keychain.get("login_username") ?? ""
    @State private var password = ""
    @State private var remember = Keychain.get("login_username") != nil
    @State private var showServer = false
    @State private var showReset = false
    @State private var triedSaved = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                BrandHeader()
                CardBox(padding: 18) {
                    VStack(spacing: 14) {
                        TextInput(label: "اسم المستخدم", text: $username, ltr: true)
                        TextInput(label: "كلمة المرور", text: $password, ltr: true, secure: true)
                        SwitchInput(label: "حفظ اسم المستخدم وكلمة المرور على هذا الجهاز", isOn: $remember)
                        BigButton(title: "دخول", icon: "arrow.left.to.line") { login() }
                        if Keychain.get("login_password") != nil {
                            BigButton(title: "دخول بالبصمة", icon: "faceid", kind: .secondary) { useSaved() }
                        }
                        Button("نسيت كلمة المرور؟") { showReset = true }
                            .font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.accentText)
                    }
                }
                Text(app.message).font(.system(size: 13)).foregroundStyle(Theme.success).multilineTextAlignment(.center)
                BigButton(title: "إعدادات الاتصال بالسيرفر", icon: "server.rack", kind: .ghost) { showServer = true }
                Text(AppInfo.versionText).font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
            .padding()
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $showServer) { NavigationStack { ServerView(firstRun: false) }.environmentObject(app) }
        .onAppear {
            if !triedSaved { triedSaved = true; useSaved() }
        }
        .sheet(isPresented: $showReset) {
            NavigationStack { ResetPasswordView(username: username) { name in username = name } }.environmentObject(app)
        }
    }

    /// The saved password stays in the iPhone Keychain; Face ID (or the passcode) is asked before it is used.
    private func useSaved() {
        guard Keychain.get("login_password") != nil, Keychain.get("login_username") != nil else { return }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "الدخول إلى معلوماتي بالبيانات المحفوظة") { ok, _ in
            DispatchQueue.main.async {
                guard ok, let name = Keychain.get("login_username"), let saved = Keychain.get("login_password") else { return }
                username = name
                password = saved
                login()
            }
        }
    }

    private func login() {
        let name = username.trimmingCharacters(in: .whitespaces)
        let pass = password
        if name.isEmpty || pass.isEmpty {
            app.alertText = "أدخل اسم المستخدم وكلمة المرور."
            return
        }
        app.run({ try await Store.authenticate(name, pass) }) { user in
            guard let user else {
                app.alertText = "اسم المستخدم أو كلمة المرور غير صحيحة."
                return
            }
            Keychain.set("login_username", remember ? name : nil)
            Keychain.set("login_password", remember ? pass : nil)
            password = ""
            app.user = user
            app.loaded = false
            app.phase = .home
            app.reload()
        }
    }
}

struct MenuItem: Identifiable {
    let icon: String
    let title: String
    let permission: String
    let route: Route
    var id: String { title }

    static let all: [MenuItem] = [
        MenuItem(icon: DocKind.civilCard.icon, title: "البطاقات المدنية", permission: "persons.view", route: .docs(.civilCard)),
        MenuItem(icon: DocKind.passport.icon, title: "الجوازات", permission: "persons.view", route: .docs(.passport)),
        MenuItem(icon: DocKind.drivingLicense.icon, title: "رخص القيادة", permission: "persons.view", route: .docs(.drivingLicense)),
        MenuItem(icon: "car.fill", title: "رخص المركبات", permission: "vehicles.view", route: .vehicles),
        MenuItem(icon: "bell.fill", title: "التنبيهات", permission: "notifications.send", route: .alerts),
        MenuItem(icon: "person.crop.circle", title: "المستخدمون", permission: "users.view", route: .users),
        MenuItem(icon: "checkmark.shield", title: "الأدوار والصلاحيات", permission: "roles.view", route: .roles),
        MenuItem(icon: "gearshape.fill", title: "الإعدادات", permission: "settings.edit", route: .settings),
    ]
}

struct MainView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        ZStack(alignment: .leading) {
            NavigationStack(path: $app.path) {
                HomeView()
                    .navigationDestination(for: Route.self) { route in destination(route) }
            }
            if app.drawerOpen {
                Color.black.opacity(0.45).ignoresSafeArea().onTapGesture { app.drawerOpen = false }
                DrawerView().transition(.move(edge: .leading))
            }
        }
        .animation(.easeOut(duration: 0.22), value: app.drawerOpen)
    }

    @ViewBuilder
    func destination(_ route: Route) -> some View {
        switch route {
        case .people: DocumentListView(kind: .civilCard)  // «الأشخاص» is now part of the civil cards page
        case .docs(let kind): DocumentListView(kind: kind)
        case .person(let id): PersonDetailView(personId: id)
        case .document(let kind, let id):
            if kind == .civilCard { PersonDetailView(personId: id) } else { DocumentDetailView(kind: kind, personId: id) }
        case .vehicles: VehiclesView()
        case .vehicle(let id): VehicleDetailView(vehicleId: id)
        case .expiring: ExpiringView()
        case .alerts: AlertsView()
        case .users: UsersView()
        case .roles: RolesView()
        case .settings: SettingsView()
        case .server: ServerView(firstRun: false)
        case .personForm(let id): PersonFormView(personId: id)
        case .docForm(let kind, let id): DocumentFormView(kind: kind, personId: id)
        case .vehicleForm(let id, let owner): VehicleFormView(vehicleId: id, ownerId: owner)
        case .userForm(let user): UserFormView(user: user)
        case .roleForm(let role): RoleFormView(role: role)
        }
    }
}

struct DrawerView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                IconDot(icon: "person.text.rectangle.fill", color: Theme.onAccent, soft: Theme.accent, size: 44)
                VStack(alignment: .leading) {
                    Text(AppInfo.name).font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.text)
                    Text(app.user?.fullName ?? "").font(.system(size: 13)).foregroundStyle(Theme.muted)
                }
            }
            .padding(.bottom, 14)
            Button { app.drawerOpen = false; app.path = NavigationPath() } label: {
                RowView(title: "لوحة التحكم", icon: "square.grid.2x2.fill", arrow: false)
            }.buttonStyle(.plain)
            ForEach(MenuItem.all.filter { app.can($0.permission) }) { item in
                Button { app.open(item.route) } label: { RowView(title: item.title, icon: item.icon, arrow: false) }
                    .buttonStyle(.plain)
            }
            Button { app.open(.server) } label: { RowView(title: "السيرفر", icon: "server.rack", arrow: false) }.buttonStyle(.plain)
            if WebUI.bundledDir != nil {
                Button {
                    app.drawerOpen = false
                    app.path = NavigationPath()
                    WebUI.useNative = false
                    app.objectWillChange.send()
                } label: { RowView(title: "الصفحات الجديدة", icon: "sparkles", arrow: false) }.buttonStyle(.plain)
            }
            Spacer()
            Button { app.logout() } label: {
                RowView(title: "خروج", icon: "rectangle.portrait.and.arrow.right", iconColors: (Theme.danger, Theme.dangerSoft), arrow: false)
            }.buttonStyle(.plain)
            Text(AppInfo.versionText).font(.system(size: 12)).foregroundStyle(Theme.muted).padding(.top, 6)
        }
        .padding(18)
        .frame(width: 300)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.surface.ignoresSafeArea())
    }
}


/// «نسيت كلمة المرور»: the old password can't be recovered (only its hash is stored), so this sets a new one.
/// Shown only on the login screen, after the server connection and the encryption key have been accepted.
struct ResetPasswordView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State var username: String
    var onDone: (String) -> Void
    @State private var password = ""
    @State private var confirm = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                CardBox(padding: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("تعيين كلمة مرور جديدة", systemImage: "key.fill").font(.headline).foregroundStyle(Theme.accentText)
                        Text("كلمة المرور القديمة لا يمكن استرجاعها لأنها محفوظة مشفّرة باتجاه واحد. اكتب اسم المستخدم وكلمة مرور جديدة، ولن يتغير شيء إلا بعد الضغط على حفظ.")
                            .font(.system(size: 14)).foregroundStyle(Theme.muted)
                        TextInput(label: "اسم المستخدم", text: $username, ltr: true)
                        TextInput(label: "كلمة المرور الجديدة", text: $password, ltr: true, secure: true)
                        TextInput(label: "تأكيد كلمة المرور", text: $confirm, ltr: true, secure: true)
                        BigButton(title: "حفظ كلمة المرور", icon: "checkmark") { save() }
                    }
                }
            }
            .padding()
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("نسيت كلمة المرور")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } } }
    }

    private func save() {
        let name = username.trimmingCharacters(in: .whitespaces)
        if name.isEmpty || password.isEmpty {
            app.alertText = "أدخل اسم المستخدم وكلمة المرور الجديدة."
            return
        }
        if password != confirm {
            app.alertText = "كلمتا المرور غير متطابقتين."
            return
        }
        let pass = password
        app.run({ try await Store.resetPassword(username: name, newPassword: pass) }) { active in
            password = ""; confirm = ""
            if (Keychain.get("login_username") ?? "").lowercased() == name.lowercased() { Keychain.set("login_password", nil) }
            onDone(name)
            dismiss()
            if active.isEmpty {
                app.alertText = "تم تغيير كلمة المرور، لكن هذا المستخدم موقوف ولن يستطيع الدخول حتى يُفعَّل."
            } else {
                app.flash("تم تغيير كلمة المرور، سجّل الدخول بها الآن")
            }
        }
    }
}
