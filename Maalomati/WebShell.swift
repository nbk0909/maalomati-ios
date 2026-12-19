import CryptoKit
import SwiftUI
import UIKit
import WebKit

// The app's pages (home, civil cards, documents, vehicles, forms) are web pages kept in the repository under Maalomati/Web.
// A copy is built into the app; a newer copy is downloaded from GitHub when the app opens, so changes to the pages
// reach the phone without installing. Reading the database, the encryption key, the camera and the card/passport
// reading stay in the app: the pages ask for them through the bridge below. The pages cannot reach the internet.

enum WebUI {
    /// Raised when the bridge changes in a way older pages or older apps would not understand.
    static let bridgeVersion = 1
    static let remoteBase = "https://raw.githubusercontent.com/nbk0909/maalomati-ios/main/Maalomati/Web/"

    struct Manifest: Codable {
        let ui: String
        let minShell: Int
        let files: [String: String]  // file name -> sha256 (hex)
    }

    /// Why the pages were not shown last time (shown on the built-in home screen), or nil.
    static var lastProblem: String? {
        get { UserDefaults.standard.string(forKey: "web_problem") }
        set { UserDefaults.standard.set(newValue, forKey: "web_problem") }
    }

    static var useNative: Bool {
        get { UserDefaults.standard.bool(forKey: "native_ui") }
        set { UserDefaults.standard.set(newValue, forKey: "native_ui") }
    }

    static var bundledDir: URL? { Bundle.main.url(forResource: "Web", withExtension: nil) }

    static var cacheRoot: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("web-ui", isDirectory: true)
    }

    static var currentDir: URL { cacheRoot.appendingPathComponent("current", isDirectory: true) }

    static func manifest(in dir: URL) -> Manifest? {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("manifest.json")) else { return nil }
        return try? JSONDecoder().decode(Manifest.self, from: data)
    }

    static func sha256(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    static func safeName(_ name: String) -> Bool {
        !name.isEmpty && name.count < 80 && !name.hasPrefix(".") && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0)) }
    }

    static func valid(_ dir: URL, _ m: Manifest) -> Bool {
        guard m.files["index.html"] != nil else { return false }
        for (name, hash) in m.files {
            guard safeName(name), let data = try? Data(contentsOf: dir.appendingPathComponent(name)), sha256(data) == hash else { return false }
        }
        return true
    }

    static func newer(_ a: String, than b: String) -> Bool { UpdateCheck.isNewer(a, build: nil, than: b, installedBuild: 0) }

    /// The downloaded pages when they are newer than the built-in ones and work with this app; otherwise the built-in pages.
    static func bestDir() -> (URL, String)? {
        guard let bundled = bundledDir, let built = manifest(in: bundled) else { return nil }
        if let cached = manifest(in: currentDir), cached.minShell <= bridgeVersion, newer(cached.ui, than: built.ui), valid(currentDir, cached) {
            return (currentDir, cached.ui)
        }
        return (bundled, built.ui)
    }

    enum UpdateResult { case none, downloaded(String), needsApp }

    /// Downloads the pages from GitHub when there is a newer version than `shown`.
    static func update(shown: String) async -> UpdateResult {
        let stamp = Int(Date().timeIntervalSince1970)
        guard let url = URL(string: remoteBase + "manifest.json?t=\(stamp)") else { return .none }
        func fetch(_ url: URL) async -> Data? {
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 20)
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200, data.count < 8_000_000 else { return nil }
            return data
        }
        guard let data = await fetch(url), let remote = try? JSONDecoder().decode(Manifest.self, from: data),
              newer(remote.ui, than: shown) else { return .none }
        if remote.minShell > bridgeVersion { return .needsApp }
        let fm = FileManager.default
        let staging = cacheRoot.appendingPathComponent("staging-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            for (name, hash) in remote.files {
                guard safeName(name), let fileURL = URL(string: remoteBase + name + "?v=\(remote.ui)"),
                      let body = await fetch(fileURL), sha256(body) == hash else { throw AppError("ملف ناقص") }
                try body.write(to: staging.appendingPathComponent(name))
            }
            try data.write(to: staging.appendingPathComponent("manifest.json"))
            if fm.fileExists(atPath: currentDir.path) { try fm.removeItem(at: currentDir) }
            try fm.moveItem(at: staging, to: currentDir)
            return .downloaded(remote.ui)
        } catch {
            try? fm.removeItem(at: staging)
            return .none
        }
    }

    /// Everything except the page's own files is blocked, so the pages cannot send anything over the internet.
    static let blockRules = """
    [{"trigger":{"url-filter":".*"},"action":{"type":"block"}},
     {"trigger":{"url-filter":"^file:"},"action":{"type":"ignore-previous-rules"}},
     {"trigger":{"url-filter":"^data:"},"action":{"type":"ignore-previous-rules"}},
     {"trigger":{"url-filter":"^blob:"},"action":{"type":"ignore-previous-rules"}},
     {"trigger":{"url-filter":"^about:"},"action":{"type":"ignore-previous-rules"}}]
    """
}

// MARK: bridge

@MainActor
final class WebBridge: NSObject, WKScriptMessageHandlerWithReply {
    let app: AppState
    weak var webView: WKWebView?
    var uiVersion = ""
    var fromCache = false
    var presentScanner: ((Bool, @escaping (ScanResult?) -> Void) -> Void)?

    init(app: AppState) { self.app = app }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        // only the app's own page files may use the bridge
        guard message.frameInfo.isMainFrame, message.frameInfo.request.url?.isFileURL ?? false,
              let body = message.body as? [String: Any], let method = body["method"] as? String else {
            replyHandler(nil, "طلب غير مسموح")
            return
        }
        let args = body["args"] as? [String: Any] ?? [:]
        Task { @MainActor in
            do {
                let result = try await self.handle(method, args)
                replyHandler(result, nil)
            } catch {
                replyHandler(nil, error.localizedDescription)
            }
        }
    }

    private func need(_ permission: String) throws {
        if !app.can(permission) { throw AppError("ليست لديك صلاحية لهذا الإجراء.") }
    }

    private func handle(_ method: String, _ args: [String: Any]) async throws -> Any {
        switch method {
        case "boot":
            return boot()
        case "snapshot":
            guard app.can("persons.view") || app.can("vehicles.view") else { return ["persons": [] as [Any], "vehicles": [] as [Any]] as [String: Any] }
            let fresh = try await Store.snapshot()
            app.snapshot = fresh
            app.loaded = true
            app.loadError = nil
            let persons: [[String: Any]] = app.can("persons.view") ? fresh.persons.map(\.json) : []
            let vehicles: [[String: Any]] = app.can("vehicles.view") ? fresh.vehicles.map(\.json) : []
            return ["persons": persons, "vehicles": vehicles] as [String: Any]
        case "photo":
            try need("persons.view")
            guard let id = JS.int(args, "id") else { return NSNull() }
            return JS.dataURL(try await Store.photo(id))
        case "savePerson":
            let person = Person(json: JS.dict(args, "person"))
            try need(person.id == 0 ? "persons.add" : "persons.edit")
            let documents = (args["documents"] as? [String] ?? ["civil_card"]).compactMap(DocKind.init(js:))
            var photo: Store.PhotoChange = .same
            let p = JS.dict(args, "photo")
            switch JS.str(p, "mode") {
            case "remove": photo = .remove
            case "set":
                guard let raw = JS.bytes(JS.str(p, "data")), let jpeg = ImageTools.jpeg(raw) else { throw AppError("تعذر قراءة الصورة.") }
                photo = .set(jpeg)
            default: break
            }
            let id = try await Store.savePerson(person, documents: documents, photo: photo)
            app.dataVersion += 1
            return id
        case "updateDocument":
            try need("persons.edit")
            guard let personId = JS.int(args, "personId"), let kind = DocKind(js: JS.str(args, "kind")) else { throw AppError("طلب غير صحيح") }
            try await Store.updateDocument(personId: personId, kind: kind, doc: Doc(json: JS.dict(args, "doc")))
            app.dataVersion += 1
            return true
        case "deletePerson":
            try need("persons.delete")
            guard let id = JS.int(args, "id") else { throw AppError("طلب غير صحيح") }
            try await Store.deletePerson(id)
            app.dataVersion += 1
            return true
        case "saveVehicle":
            let vehicle = Vehicle(json: JS.dict(args, "vehicle"))
            try need(vehicle.id == 0 ? "vehicles.add" : "vehicles.edit")
            try await Store.saveVehicle(vehicle)
            app.dataVersion += 1
            return true
        case "deleteVehicle":
            try need("vehicles.delete")
            guard let id = JS.int(args, "id") else { throw AppError("طلب غير صحيح") }
            try await Store.deleteVehicle(id)
            app.dataVersion += 1
            return true
        case "scan":
            guard let presentScanner else { throw AppError("الكاميرا غير متاحة الآن.") }
            let passport = (args["passport"] as? Bool) ?? false
            let result: ScanResult? = await withCheckedContinuation { continuation in
                presentScanner(passport) { continuation.resume(returning: $0) }
            }
            return result?.json ?? NSNull()
        case "openURL":
            let text = JS.str(args, "url")
            let allowed = text.range(of: "^tel:\\+?[0-9]{6,15}$", options: .regularExpression) != nil
                || text.hasPrefix("https://wa.me/")
            guard allowed, let url = URL(string: text) else { throw AppError("رابط غير مسموح") }
            _ = await UIApplication.shared.open(url)
            return true
        case "copy":
            UIPasteboard.general.string = JS.str(args, "text")
            return true
        case "openNative":
            let routes: [String: (Route, String?)] = [
                "alerts": (.alerts, "notifications.send"), "users": (.users, "users.view"), "roles": (.roles, "roles.view"),
                "settings": (.settings, "settings.edit"), "server": (.server, nil),
            ]
            guard let entry = routes[JS.str(args, "screen")] else { throw AppError("صفحة غير معروفة") }
            if let permission = entry.1 { try need(permission) }
            app.path.append(entry.0)
            return true
        case "logout":
            app.logout()
            return true
        case "useNative":
            WebUI.useNative = true
            app.objectWillChange.send()
            return true
        default:
            throw AppError("أمر غير معروف: \(method)")
        }
    }

    private func boot() -> [String: Any] {
        let user = app.user
        let catalog: [[String: Any]] = Catalog.makes.map { ["name": $0.name, "aliases": $0.aliases ?? [], "models": $0.models ?? []] }
        let lists: [String: Any] = [
            "documentStatus": Lists.documentStatus, "genders": Lists.genders, "nationalities": Lists.nationalities,
            "countries": Lists.countries, "passportIssuePlaces": Lists.passportIssuePlaces, "issuingAuthorities": Lists.issuingAuthorities,
            "drivingLicenseTypes": Lists.drivingLicenseTypes, "vehicleColors": Lists.vehicleColors, "bloodTypes": Lists.bloodTypes,
            "housingTypes": Lists.housingTypes, "registrationTypes": Lists.registrationTypes, "vehicleMakes": Lists.vehicleMakes,
            "kuwaitAreas": Lists.kuwaitAreas, "areasByGovernorate": Lists.areasByGovernorate.map { [$0.0, $0.1] as [Any] },
            "areaAliases": Lists.areaAliases,
        ]
        let days = UserDefaults.standard.object(forKey: "alert_days") as? Int ?? 30
        return [
            "bridge": WebUI.bridgeVersion, "appVersion": AppInfo.version, "appBuild": UpdateCheck.installedBuild, "ui": uiVersion,
            "user": ["username": user?.username ?? "", "fullName": user?.fullName ?? "", "permissions": user?.permissions ?? []] as [String: Any],
            "status": app.message, "alertDays": days, "lists": lists, "catalog": catalog,
        ]
    }
}

// MARK: the web view

struct WebPageView: UIViewRepresentable {
    let bridge: WebBridge
    @Binding var failed: Bool

    final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: WebPageView
        var loadedVersion = ""
        init(_ parent: WebPageView) { self.parent = parent }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let url = navigationAction.request.url
            if url?.isFileURL == true || url?.scheme == "about" || url?.scheme == "data" || url?.scheme == "blob" {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            parent.fallBack(webView, reason: "تعذر فتح الصفحات: " + error.localizedDescription)
        }

        /// Pages that do not start (a broken download) are replaced by the built-in ones; built-in pages that do not start
        /// give way to the native screens.
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            let page = parent
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
                webView.evaluateJavaScript("window.maalomatiReady === true ? 'ok' : String(window.maalomatiError || 'الصفحات لم تبدأ')") { value, error in
                    let state = (value as? String) ?? (error?.localizedDescription ?? "الصفحات لم تبدأ")
                    Task { @MainActor in
                        if state == "ok" { WebUI.lastProblem = nil } else { page.fallBack(webView, reason: state) }
                    }
                }
            }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.addScriptMessageHandler(bridge, contentWorld: .page, name: "native")
        config.websiteDataStore = .nonPersistent()
        config.allowsInlineMediaPlayback = false
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 0x0A / 255, green: 0x13 / 255, blue: 0x22 / 255, alpha: 1)
        webView.scrollView.backgroundColor = webView.backgroundColor
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsLinkPreview = false
        bridge.webView = webView
        let page = self
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "maalomati-offline", encodedContentRuleList: WebUI.blockRules) { list, _ in
            Task { @MainActor in
                guard let list else {
                    WebUI.lastProblem = "تعذر تجهيز حماية الصفحات"
                    page.failed = true  // without the block the pages are not shown; the built-in screens are used instead
                    return
                }
                webView.configuration.userContentController.add(list)
                page.load(webView)
            }
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    @MainActor
    func fallBack(_ webView: WKWebView, reason: String) {
        WebUI.lastProblem = "الصفحات \(bridge.uiVersion): \(reason)"
        if bridge.fromCache {
            try? FileManager.default.removeItem(at: WebUI.currentDir)
            load(webView)
        } else {
            failed = true
        }
    }

    @MainActor
    func load(_ webView: WKWebView) {
        guard let best = WebUI.bestDir() else {
            failed = true
            return
        }
        bridge.uiVersion = best.1
        bridge.fromCache = best.0 == WebUI.currentDir
        webView.loadFileURL(best.0.appendingPathComponent("index.html"), allowingReadAccessTo: best.0)
    }
}

struct WebMainView: View {
    @EnvironmentObject var app: AppState
    @StateObject private var holder = BridgeHolder()
    @State private var failed = false
    @State private var scanPassport = false
    @State private var showScanner = false
    @State private var scanDone: ((ScanResult?) -> Void)?
    @State private var scanResult: ScanResult?

    final class BridgeHolder: ObservableObject { var bridge: WebBridge? }

    var body: some View {
        if failed {
            MainView()
        } else {
            NavigationStack(path: $app.path) {
                WebPageView(bridge: bridge, failed: $failed)
                    .ignoresSafeArea()
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationDestination(for: Route.self) { route in MainView().destination(route) }
            }
            .sheet(isPresented: $showScanner, onDismiss: {
                scanDone?(scanResult)
                scanDone = nil
                scanResult = nil
            }) {
                CardScannerView(passport: scanPassport) { result in scanResult = result }
            }
            .task { await refreshPages() }
        }
    }

    private var bridge: WebBridge {
        if let existing = holder.bridge { return existing }
        let made = WebBridge(app: app)
        made.presentScanner = { passport, done in
            scanPassport = passport
            scanResult = nil
            scanDone = done
            showScanner = true
        }
        holder.bridge = made
        return made
    }

    /// Newer pages from GitHub: shown at once when the page is not in the middle of a form, otherwise next time.
    private func refreshPages() async {
        let current = bridge.uiVersion.isEmpty ? (WebUI.bestDir()?.1 ?? "") : bridge.uiVersion
        switch await WebUI.update(shown: current) {
        case .downloaded(let version):
            guard let webView = bridge.webView else { return }
            let idle = (try? await webView.evaluateJavaScript("window.maalomatiIdle ? window.maalomatiIdle() : true")) as? Bool ?? true
            if idle, let best = WebUI.bestDir(), best.1 == version {
                bridge.uiVersion = best.1
                bridge.fromCache = best.0 == WebUI.currentDir
                webView.loadFileURL(best.0.appendingPathComponent("index.html"), allowingReadAccessTo: best.0)
                app.flash("تم تحديث الصفحات")
            }
        case .needsApp, .none:
            break
        }
    }
}
