import SwiftUI

struct LoadingState: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        if !app.loaded {
            HStack { Spacer(); ProgressView().tint(Theme.accentText); Spacer() }.padding(30)
        } else if let error = app.loadError {
            CardBox {
                VStack(alignment: .leading, spacing: 10) {
                    Label("تعذر تحميل البيانات", systemImage: "exclamationmark.triangle").foregroundStyle(Theme.danger)
                    Text(error).font(.system(size: 13)).foregroundStyle(Theme.muted)
                    BigButton(title: "إعادة التحميل", icon: "arrow.clockwise", kind: .secondary) { app.reload() }
                }
            }
        }
    }
}

struct DrawerButton: View {
    @EnvironmentObject var app: AppState
    var body: some View {
        Button { app.drawerOpen = true } label: { Image(systemName: "line.3.horizontal") }
    }
}

struct StatTile: View {
    let title: String
    let value: Int
    let icon: String
    var colors: (Color, Color) = (Theme.accentText, Theme.soft)

    var body: some View {
        CardBox {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(value)").font(.system(size: 26, weight: .bold)).foregroundStyle(Theme.text)
                    Text(title).font(.system(size: 13)).foregroundStyle(Theme.muted)
                }
                Spacer()
                IconDot(icon: icon, color: colors.0, soft: colors.1, size: 40)
            }
        }
    }
}

struct ExpiryRow: View {
    let item: ExpiringItem
    var body: some View {
        RowView(title: item.ownerName.isEmpty ? "-" : item.ownerName,
                subtitle: "\(item.documentName) · \(item.expiryDate)",
                badge: Rules.shortDays(item.daysRemaining),
                badgeColors: Theme.statusColors(item.daysRemaining),
                icon: item.icon, iconColors: Theme.statusColors(item.daysRemaining))
    }
}

func route(for item: ExpiringItem) -> Route {
    switch item.entity {
    case .civilCard: return .person(item.entityId)
    case .passport: return .document(.passport, item.entityId)
    case .drivingLicense: return .document(.drivingLicense, item.entityId)
    case .vehicleLicense: return .vehicle(item.entityId)
    }
}

struct HomeView: View {
    @EnvironmentObject var app: AppState
    @AppStorage("alert_days") private var alertDays = 30

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour < 12 ? "صباح الخير" : "مساء الخير"
    }

    var body: some View {
        let snapshot = app.snapshot
        let expiring = Store.expiringItems(snapshot, days: alertDays)
        let expired = expiring.filter { ($0.daysRemaining ?? 0) < 0 }.count
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(greeting)، \(app.user?.fullName.isEmpty == false ? app.user!.fullName : app.user?.username ?? "")")
                        .font(.system(size: 24, weight: .bold)).foregroundStyle(Theme.text)
                    Text(app.message).font(.system(size: 13)).foregroundStyle(Theme.muted)
                }
                LoadingState()
                if app.can("persons.view") || app.can("vehicles.view") {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        Button { app.open(.docs(.civilCard)) } label: { StatTile(title: "البطاقات المدنية", value: snapshot.persons.count, icon: DocKind.civilCard.icon) }
                            .buttonStyle(.plain).disabled(!app.can("persons.view"))
                        Button { app.open(.vehicles) } label: { StatTile(title: "المركبات", value: snapshot.vehicles.count, icon: "car.fill") }
                            .buttonStyle(.plain).disabled(!app.can("vehicles.view"))
                        Button { app.open(.expiring) } label: {
                            StatTile(title: "تنتهي خلال \(alertDays) يوم", value: expiring.count - expired, icon: "clock.fill",
                                     colors: (Theme.warning, Theme.warningSoft))
                        }.buttonStyle(.plain)
                        Button { app.open(.expiring) } label: {
                            StatTile(title: "منتهية", value: expired, icon: "exclamationmark.circle.fill", colors: (Theme.danger, Theme.dangerSoft))
                        }.buttonStyle(.plain)
                    }

                    SectionTitle(title: "أقرب الانتهاءات", icon: "calendar.badge.exclamationmark")
                    CardBox(padding: 0) {
                        let nearest = Array(expiring.prefix(5))
                        if nearest.isEmpty {
                            Text(app.loaded ? "لا توجد وثائق قريبة الانتهاء" : "…").foregroundStyle(Theme.muted).padding(14)
                        }
                        ForEach(nearest) { item in
                            NavigationLink(value: route(for: item)) { ExpiryRow(item: item) }.buttonStyle(.plain)
                            if item.id != nearest.last?.id { Divider().overlay(Theme.border.opacity(0.5)) }
                        }
                        if expiring.count > 5 {
                            Divider().overlay(Theme.border.opacity(0.5))
                            NavigationLink(value: Route.expiring) {
                                Text("عرض الكل (\(expiring.count))").font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Theme.accentText).frame(maxWidth: .infinity).padding(12)
                            }
                        }
                    }
                }

                SectionTitle(title: "الأقسام", icon: "square.grid.2x2")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(MenuItem.all.filter { app.can($0.permission) }) { item in
                        NavigationLink(value: item.route) {
                            VStack(spacing: 8) {
                                IconDot(icon: item.icon, size: 44)
                                Text(item.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity, minHeight: 104)
                            .background(Theme.card)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                if let problem = WebUI.lastProblem {
                    CardBox {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("هذه الشاشات القديمة: الصفحات الجديدة ما اشتغلت", systemImage: "exclamationmark.triangle")
                                .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.warning)
                            Text(problem).font(.system(size: 12)).foregroundStyle(Theme.muted).textSelection(.enabled)
                            BigButton(title: "تجربة الصفحات الجديدة مرة ثانية", icon: "arrow.clockwise", kind: .secondary) {
                                WebUI.lastProblem = nil
                                WebUI.useNative = false
                                app.path = NavigationPath()
                                app.objectWillChange.send()
                            }
                        }
                    }
                }
                Text(AppInfo.versionText).font(.system(size: 12)).foregroundStyle(Theme.muted).frame(maxWidth: .infinity)
            }
            .padding()
        }
        .screenBackground()
        .refreshable { app.reload() }
        .navigationTitle(AppInfo.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) { DrawerButton() }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { app.reload() } label: { Image(systemName: "arrow.clockwise") }
            }
        }
    }
}
