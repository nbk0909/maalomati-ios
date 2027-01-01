import SwiftUI

struct TextInput: View {
    let label: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var ltr = false
    var secure = false

    var body: some View {
        FieldBox(label: label) {
            Group {
                if secure {
                    SecureField("", text: $text)
                } else {
                    TextField("", text: $text)
                }
            }
            .keyboardType(keyboard)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .foregroundStyle(Theme.text)
            .multilineTextAlignment(.center)
            .environment(\.layoutDirection, ltr ? .leftToRight : .rightToLeft)
        }
    }
}

struct MultilineInput: View {
    let label: String
    @Binding var text: String

    var body: some View {
        FieldBox(label: label) {
            TextField("", text: $text, axis: .vertical)
                .lineLimit(2...6)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.text)
                .padding(.vertical, 10)
        }
    }
}

struct SwitchInput: View {
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(label).foregroundStyle(Theme.text)
        }
        .tint(Theme.accent)
        .padding(.horizontal, 12)
        .frame(minHeight: 46)
        .background(Theme.field)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// A value picked from a list (with search); free text allowed unless `freeText` is false.
struct ChoiceInput: View {
    let label: String
    @Binding var value: String
    let options: [String]
    var freeText = true
    var resolver: ((String) -> String)?
    @State private var open = false

    var body: some View {
        FieldBox(label: label) {
            Button { open = true } label: {
                ZStack {
                    Text(value.isEmpty ? "—" : value).foregroundStyle(value.isEmpty ? Theme.muted : Theme.text)
                        .multilineTextAlignment(.center).padding(.horizontal, 22)
                    HStack {
                        Spacer()
                        Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $open) {
            ChoicePicker(title: label, options: options, freeText: freeText, current: value) { picked in
                if let resolver, !picked.isEmpty {
                    let resolved = resolver(picked)
                    value = resolved.isEmpty ? picked : resolved
                } else {
                    value = picked
                }
            }
        }
    }
}

struct ChoicePicker: View {
    let title: String
    let options: [String]
    let freeText: Bool
    let current: String
    let onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                let term = Rules.normalize(search)
                let shown = term.isEmpty ? options : options.filter { Rules.normalize($0).contains(term) }
                if freeText && !search.trimmingCharacters(in: .whitespaces).isEmpty && !options.contains(search) {
                    Button { pick(search.trimmingCharacters(in: .whitespaces)) } label: {
                        Label("استخدام «\(search)»", systemImage: "plus.circle").foregroundStyle(Theme.accentText)
                    }
                    .listRowBackground(Theme.card)
                }
                ForEach(shown, id: \.self) { option in
                    Button { pick(option) } label: {
                        HStack {
                            Text(option).foregroundStyle(Theme.text)
                            Spacer()
                            if option == current { Image(systemName: "checkmark").foregroundStyle(Theme.accentText) }
                        }
                    }
                    .listRowBackground(Theme.card)
                }
                if !current.isEmpty {
                    Button(role: .destructive) { pick("") } label: { Label("مسح القيمة", systemImage: "xmark.circle") }
                        .listRowBackground(Theme.card)
                }
            }
            .screenBackground()
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "بحث")
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }

    private func pick(_ value: String) {
        onPick(value)
        dismiss()
    }
}

/// An optional date stored as ISO text ("YYYY-MM-DD").
struct DateInput: View {
    let label: String
    @Binding var iso: String?
    @State private var open = false
    @State private var draft = Date()

    var body: some View {
        FieldBox(label: label) {
            Button {
                draft = Day.date(iso) ?? Date()
                open = true
            } label: {
                ZStack {
                    Text(iso.map(Day.marked) ?? "—").foregroundStyle(iso == nil ? Theme.muted : Theme.text).monospacedDigit()
                    HStack {
                        Spacer()
                        Image(systemName: "calendar").foregroundStyle(Theme.muted)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $open) {
            NavigationStack {
                VStack(spacing: 16) {
                    DatePicker("", selection: $draft, displayedComponents: .date)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .environment(\.calendar, Calendar(identifier: .gregorian))
                        .environment(\.locale, Locale(identifier: "en_GB"))
                    Text(Day.marked(Day.iso(draft) ?? "")).font(.title3.monospacedDigit()).foregroundStyle(Theme.text)
                    BigButton(title: "تم", icon: "checkmark") {
                        iso = Day.iso(draft)
                        open = false
                    }
                    if iso != nil {
                        BigButton(title: "مسح التاريخ", icon: "xmark", kind: .danger) {
                            iso = nil
                            open = false
                        }
                    }
                    Spacer()
                }
                .padding()
                .background(Theme.bg.ignoresSafeArea())
                .navigationTitle(label)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { open = false } } }
            }
            .presentationDetents([.medium, .large])
            .environment(\.layoutDirection, .rightToLeft)
            .preferredColorScheme(.dark)
        }
    }
}
