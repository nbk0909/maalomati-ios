import SwiftUI
import UIKit

/// Looks at the GitHub release «latest» (public, no token) and tells when a newer version than this one was built.
@MainActor
final class UpdateCheck: ObservableObject {
    static let ipaLink = "https://github.com/nbk0909/maalomati-ios/releases/download/latest/Maalomati.ipa"
    static let infoLink = "https://github.com/nbk0909/maalomati-ios/releases/download/latest/version.json"

    struct Info: Decodable { let version: String; let build: Int? }

    @Published var newer: String?   // the newer version, while the notice is shown
    private var lastCheck: Date?
    private var hidden: String?     // version the user closed the notice for (until the app is opened again)

    nonisolated static var installedBuild: Int { Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0 }

    /// a > b by numbers (3.0.10 > 3.0.9), then by build number.
    nonisolated static func isNewer(_ version: String, build: Int?, than installed: String, installedBuild: Int) -> Bool {
        let a = version.split(separator: ".").map { Int($0) ?? 0 }
        let b = installed.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        if let build { return build > installedBuild }
        return false
    }

    func check(force: Bool = false) {
        if !force, let lastCheck, Date().timeIntervalSince(lastCheck) < 30 * 60 { return }
        lastCheck = Date()
        guard let url = URL(string: Self.infoLink) else { return }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 15)
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        Task {
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let info = try? JSONDecoder().decode(Info.self, from: data) else { return }  // no internet or no file yet: say nothing
            let latest = info.version.trimmingCharacters(in: .whitespaces)
            if Self.isNewer(latest, build: info.build, than: AppInfo.version, installedBuild: Self.installedBuild), hidden != latest {
                newer = latest
            } else {
                newer = nil
            }
        }
    }

    func later() {
        hidden = newer
        newer = nil
    }
}

struct UpdateBanner: View {
    @ObservedObject var updates: UpdateCheck
    @EnvironmentObject var app: AppState

    var body: some View {
        if let version = updates.newer {
            VStack(alignment: .leading, spacing: 10) {
                Label("نسخة جديدة من معلوماتي متوفرة", systemImage: "arrow.down.circle.fill")
                    .font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.accentText)
                Text("النسخة الجديدة \(version)، والمثبتة عندك \(AppInfo.version). حمّل الملف وثبّته بـ Sideloadly من الكمبيوتر كالعادة، وبياناتك تبقى كما هي.")
                    .font(.system(size: 13)).foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button {
                        if let url = URL(string: UpdateCheck.ipaLink) { UIApplication.shared.open(url) }
                    } label: {
                        Text("تحميل").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.onAccent)
                            .frame(maxWidth: .infinity).padding(10).background(Theme.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    Button {
                        UIPasteboard.general.string = UpdateCheck.ipaLink
                        app.flash("تم نسخ رابط التحميل")
                    } label: {
                        Text("نسخ الرابط").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text)
                            .frame(maxWidth: .infinity).padding(10).background(Theme.glass)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    Button { updates.later() } label: {
                        Text("لاحقاً").font(.system(size: 14)).foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity).padding(10)
                    }
                }
            }
            .padding(14)
            .background(Theme.card)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.accentText.opacity(0.5), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}
