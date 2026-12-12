import SwiftUI
import UIKit

struct ExpiringView: View {
    @EnvironmentObject var app: AppState
    @AppStorage("alert_days") private var alertDays = 30
    @State private var days = -1
    @State private var search = ""

    var body: some View {
        let window = days < 0 ? alertDays : days
        let items = Store.expiringItems(app.snapshot, days: window).filter {
            Rules.matches(search, $0.ownerName, $0.documentNumber, $0.documentName)
        }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                SearchBox(hint: "بحث بالاسم أو رقم الوثيقة…", text: $search)
                Picker("", selection: $days) {
                    Text("\(alertDays) يوم").tag(-1)
                    Text("٧").tag(7)
                    Text("٦٠").tag(60)
                    Text("٩٠").tag(90)
                    Text("سنة").tag(365)
                }
                .pickerStyle(.segmented)
                LoadingState()
                Text("\(items.count) وثيقة منتهية أو تنتهي خلال \(window) يوم").font(.system(size: 13)).foregroundStyle(Theme.muted)
                CardBox(padding: 0) {
                    if items.isEmpty && app.loaded { EmptyNote(text: "لا توجد وثائق قريبة الانتهاء") }
                    ForEach(items) { item in
                        NavigationLink(value: route(for: item)) { ExpiryRow(item: item) }.buttonStyle(.plain)
                        if item.id != items.last?.id { Divider().overlay(Theme.border.opacity(0.5)) }
                    }
                }
            }
            .padding()
        }
        .screenBackground()
        .refreshable { app.reload() }
        .navigationTitle("الوثائق قريبة الانتهاء")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AlertsView: View {
    @EnvironmentObject var app: AppState
    @AppStorage("alert_days") private var alertDays = 30
    @AppStorage("alerts_sent") private var sentRaw = ""

    private var sent: Set<String> { Set(sentRaw.split(separator: "|").map(String.init)) }

    private func key(_ item: ExpiringItem) -> String { "\(item.id)@\(item.expiryDate)" }

    var body: some View {
        let items = Store.expiringItems(app.snapshot, days: alertDays)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                CardBox {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("تنبيهات واتساب", systemImage: "message.fill").font(.headline).foregroundStyle(Theme.accentText)
                        Text("اضغط «واتساب» عند أي وثيقة، تنفتح رسالة التنبيه جاهزة لصاحبها وترسلها أنت. الإرسال التلقائي يبقى من برنامج اللابتوب.")
                            .font(.system(size: 13)).foregroundStyle(Theme.muted)
                    }
                }
                LoadingState()
                Text("\(items.count) وثيقة خلال \(alertDays) يوم").font(.system(size: 13)).foregroundStyle(Theme.muted)
                ForEach(items) { item in
                    let digits = Rules.phoneDigits(item.ownerPhone)
                    let wasSent = sent.contains(key(item))
                    CardBox(padding: 0) {
                        NavigationLink(value: route(for: item)) { ExpiryRow(item: item) }.buttonStyle(.plain)
                        Divider().overlay(Theme.border.opacity(0.5))
                        HStack(spacing: 10) {
                            Button {
                                let body = Rules.whatsappBody(item)
                                let text = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                                openURL("https://wa.me/\(digits)?text=\(text)")
                                markSent(item)
                            } label: {
                                Label(wasSent ? "أُرسل · إعادة" : "واتساب", systemImage: wasSent ? "checkmark.circle.fill" : "paperplane.fill")
                                    .font(.system(size: 14, weight: .semibold))
                            }
                            .disabled(digits.isEmpty)
                            Spacer()
                            Button {
                                UIPasteboard.general.string = Rules.whatsappBody(item)
                                app.flash("تم نسخ الرسالة")
                            } label: {
                                Label("نسخ الرسالة", systemImage: "doc.on.doc").font(.system(size: 14))
                            }
                        }
                        .padding(12)
                        if digits.isEmpty {
                            Text("لا يوجد رقم هاتف لصاحب الوثيقة").font(.system(size: 12)).foregroundStyle(Theme.warning)
                                .padding(.horizontal, 12).padding(.bottom, 10)
                        }
                    }
                }
            }
            .padding()
        }
        .screenBackground()
        .refreshable { app.reload() }
        .navigationTitle("التنبيهات")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func markSent(_ item: ExpiringItem) {
        var all = sent
        all.insert(key(item))
        sentRaw = all.sorted().joined(separator: "|")
    }
}
