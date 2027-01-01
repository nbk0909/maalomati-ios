import SwiftUI

/// Dark navy with a blue accent (was green until 3.1.1); same colours as the pages, Maalomati/Web/style.css.
enum Theme {
    static let bg = Color(hex: 0x111728)
    static let surface = Color(hex: 0x12192A)
    static let card = Color(hex: 0x1D2333)
    static let field = Color(hex: 0x192033)
    static let active = Color(hex: 0x1F2938)
    static let border = Color(hex: 0x384152)
    static let text = Color(hex: 0xF8FAFC)
    static let muted = Color(hex: 0x98A1B4)
    static let accent = Color(hex: 0x2F7CF6)
    static let accentText = Color(hex: 0x74A9FF)
    static let onAccent = Color(hex: 0xFFFFFF)
    static let soft = Color(hex: 0x16325F)
    static let warning = Color(hex: 0xFBBF24)
    static let danger = Color(hex: 0xF87171)
    static let success = Color(hex: 0x77DD89)
    static let successSoft = Color(hex: 0x1C3A2B)
    static let warningSoft = Color(hex: 0x3B3220)
    static let dangerSoft = Color(hex: 0x3D2229)
    static let neutralSoft = Color(hex: 0x2A3242)
    static let glass = Color(hex: 0x273142)
    static let radius: CGFloat = 16
    static let pad: CGFloat = 16

    static func statusColors(_ days: Int?) -> (Color, Color) {
        guard let days else { return (muted, neutralSoft) }
        if days < 0 { return (danger, dangerSoft) }
        if days == 0 { return (warning, warningSoft) }
        return (success, successSoft)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}

struct CardBox<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(Theme.border.opacity(0.6), lineWidth: 0.5))
    }
}

struct IconDot: View {
    let icon: String
    var color: Color = Theme.accentText
    var soft: Color = Theme.soft
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(soft)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}

struct Avatar: View {
    let text: String
    var size: CGFloat = 42
    var color: Color = Theme.accentText
    var soft: Color = Theme.soft

    var body: some View {
        Text(text)
            .font(.system(size: size * 0.38, weight: .bold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(soft)
            .clipShape(Circle())
    }
}

struct Chip: View {
    let text: String
    var colors: (Color, Color) = (Theme.muted, Theme.neutralSoft)

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(colors.0)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(colors.1)
            .clipShape(Capsule())
    }
}

/// A list row: icon or avatar, title, subtitle, coloured badge and an arrow.
struct RowView: View {
    let title: String
    var subtitle: String = ""
    var badge: String = ""
    var badgeColors: (Color, Color)?
    var icon: String?
    var iconColors: (Color, Color)?
    var avatar: String?
    var arrow = true

    var body: some View {
        HStack(spacing: 12) {
            if let avatar {
                Avatar(text: avatar)
            } else if let icon {
                IconDot(icon: icon, color: iconColors?.0 ?? Theme.accentText, soft: iconColors?.1 ?? Theme.soft, size: 40)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                if !subtitle.isEmpty {
                    let line = Day.marked(subtitle)
                    Text(line).font(.system(size: 13)).foregroundStyle(Theme.muted).lineLimit(line == subtitle ? 1 : 2)  // a date is never cut
                }
            }
            Spacer(minLength: 4)
            if !badge.isEmpty { Chip(text: badge, colors: badgeColors ?? (Theme.muted, Theme.neutralSoft)) }
            if arrow {
                Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .contentShape(Rectangle())
    }
}

struct SectionTitle: View {
    let title: String
    var icon: String?

    var body: some View {
        HStack(spacing: 8) {
            if let icon { Image(systemName: icon).foregroundStyle(Theme.accentText) }
            Text(title).font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.text)
            Spacer()
        }
        .padding(.top, 8)
    }
}

/// Label / value rows of a detail page; empty values are left out.
/// Each label sits beside its value on one centred line; two short items share a line.
struct InfoSection: View {
    let title: String
    var icon: String?
    let rows: [(String, String, Color?)]

    private typealias Item = (String, String, Color?)

    private static func isShort(_ item: Item) -> Bool { item.0.count + item.1.count <= 22 && !item.0.isEmpty }

    private static func lines(_ items: [Item]) -> [[Item]] {
        var result: [[Item]] = []
        var index = 0
        while index < items.count {
            let item = items[index]
            if index + 1 < items.count, isShort(item), isShort(items[index + 1]) {
                result.append([item, items[index + 1]])
                index += 2
            } else {
                result.append([item])
                index += 1
            }
        }
        return result
    }

    var body: some View {
        let shown = rows.filter { !$0.1.trimmingCharacters(in: .whitespaces).isEmpty }
        let grouped = Self.lines(shown)
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: title, icon: icon)
            CardBox(padding: 0) {
                if shown.isEmpty {
                    Text("لا توجد بيانات").foregroundStyle(Theme.muted).frame(maxWidth: .infinity).padding(14)
                } else {
                    ForEach(Array(grouped.enumerated()), id: \.offset) { index, line in
                        HStack(spacing: 0) {
                            ForEach(Array(line.enumerated()), id: \.offset) { cell, item in
                                if cell > 0 { Divider().frame(height: 22).overlay(Theme.border.opacity(0.6)) }
                                InfoCell(label: item.0, value: item.1, color: item.2)
                            }
                        }
                        .padding(.vertical, 11)
                        if index < grouped.count - 1 { Divider().overlay(Theme.border.opacity(0.5)) }
                    }
                }
            }
        }
    }
}

struct InfoCell: View {
    let label: String
    let value: String
    var color: Color?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if !label.isEmpty {
                Text(label + ":").font(.system(size: 13)).foregroundStyle(Theme.muted).fixedSize()
            }
            Text(Day.marked(value)).font(.system(size: 15, weight: .semibold)).foregroundStyle(color ?? Theme.text)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 10)
    }
}

enum ButtonKind { case primary, secondary, danger, ghost }

struct BigButton: View {
    let title: String
    var icon: String?
    var kind: ButtonKind = .primary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon) }
                Text(title).font(.system(size: 16, weight: .bold))
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(foreground)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(kind == .ghost ? Theme.border : .clear))
        }
        .buttonStyle(.plain)
    }

    private var foreground: Color {
        switch kind {
        case .primary: return Theme.onAccent
        case .secondary: return Theme.text
        case .danger: return Theme.danger
        case .ghost: return Theme.accentText
        }
    }

    private var background: Color {
        switch kind {
        case .primary: return Theme.accent
        case .secondary: return Theme.glass
        case .danger: return Theme.dangerSoft
        case .ghost: return .clear
        }
    }
}

/// Text field styled for the dark theme.
struct FieldBox<Content: View>: View {
    let label: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 13)).foregroundStyle(Theme.muted)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 96, alignment: .leading)
            content
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 46)
        .background(Theme.field)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.border.opacity(0.7), lineWidth: 0.5))
    }
}

struct LTR: ViewModifier {
    func body(content: Content) -> some View { content.environment(\.layoutDirection, .leftToRight) }
}

extension View {
    func screenBackground() -> some View {
        self.scrollContentBackground(.hidden).background(Theme.bg.ignoresSafeArea())
    }
}
