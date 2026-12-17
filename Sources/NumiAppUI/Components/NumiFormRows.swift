import SwiftUI
import NumiCore

/// Keep the label visible after a value is entered, including with accessibility text.
struct NumiValueRow<Content: View>: View {
    let title: String
    var icon: String? = nil
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                             : AnyLayout(HStackLayout(spacing: 8))
        layout {
            HStack(spacing: 8) {
                if let icon { NumiSymbol(systemName: icon, size: 21).frame(width: 24).accessibilityHidden(true) }
                Text(title).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !stacked { Spacer(minLength: 0) }
            content()
                .font(NumiFont.rounded(size: 16, weight: .bold))
                .multilineTextAlignment(stacked ? .leading : .trailing)
                .padding(.leading, stacked && icon != nil ? 32 : 0)
        }
        .foregroundStyle(NumiColor.textPrimary)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct NumiEntryRow: View {
    let title: String
    @Binding var text: String
    let id: String
    var currency: String? = nil
    var integer = false
    var hint = ""
    @FocusState private var focused: Bool

    var body: some View {
        NumiValueRow(title: title) {
            HStack(spacing: 6) {
                TextField(title, text: $text, prompt: Text(hint.isEmpty ? (currency == nil ? "…" : "0") : hint))
                    .textFieldStyle(.plain)
                    .focused($focused)
                    #if os(iOS)
                    .keyboardType(integer ? .numberPad : currency.map {
                        Money.fractionDigits(for: $0) == 0 ? .numberPad : .decimalPad
                    } ?? .default)
                    // On the first tap place the caret at the end of right-aligned values.
                    // Subsequent taps position the caret normally.
                    .allowsHitTesting(focused || text.isEmpty)
                    #endif
                    .frame(minWidth: 68, minHeight: 44)
                    .accessibilityLabel(title)
                    .accessibilityIdentifier(id)
                if let currency {
                    Text(currency).font(NumiFont.footnote).foregroundStyle(NumiColor.textSecondary)
                }
                if focused && !text.isEmpty { NumiClearFieldButton(text: $text) }
            }
        }
        .onTapGesture { focused = true }
        .tint(NumiColor.accentDeep)
    }
}

struct NumiMenuRow<Value: Hashable>: View {
    let title: String
    var icon: String? = nil
    @Binding var selection: Value
    let values: [Value]
    let id: String
    let label: (Value) -> String

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(values, id: \.self) { value in Text(label(value)).tag(value) }
            }
        } label: {
            NumiValueRow(title: title, icon: icon) {
                HStack(spacing: 6) {
                    Text(label(selection)).fixedSize(horizontal: false, vertical: true)
                    NumiSymbol(systemName: "chevron.right", size: 15).foregroundStyle(NumiColor.textSecondary)
                }
            }
        }
        .buttonStyle(NumiPressStyle())
        .disabled(values.isEmpty)
        .accessibilityLabel(title)
        .accessibilityValue(label(selection))
        .accessibilityIdentifier(id)
    }
}

struct NumiDayRow: View {
    let title: String
    @Binding var date: Date
    var earliest = Date.distantPast
    var shortcuts = false
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            NumiValueRow(title: title, icon: "calendar") {
                HStack(spacing: 6) {
                    Text(date.numiFormatted(.dateTime.year().month().day()))
                    NumiSymbol(systemName: "chevron.right", size: 15).foregroundStyle(NumiColor.textSecondary)
                }
            }
        }
        .buttonStyle(NumiPressStyle())
        .numiSheet(isPresented: $showing) {
            NumiDaySheet(title: title, initial: date, earliest: earliest, shortcuts: shortcuts) { date = $0 }
        }
    }
}

struct NumiDaySheet: View {
    let title: String
    let earliest: Date
    let shortcuts: Bool
    let prefix: String
    let confirm: String
    let context: String?
    let onSelect: (Date) -> Void
    @State private var selection: Date
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    private let calendar = Calendar.current
    private let offsets = [3, 6, 12]

    init(title: String, initial: Date, earliest: Date = .distantPast, shortcuts: Bool = false,
         prefix: String = "calendar", confirm: String = NumiLocalized.string("common.done"),
         context: String? = nil, onSelect: @escaping (Date) -> Void) {
        self.title = title
        self.earliest = earliest
        self.shortcuts = shortcuts
        self.prefix = prefix
        self.confirm = confirm
        self.context = context
        self.onSelect = onSelect
        _selection = State(initialValue: initial)
    }

    private func deadline(_ months: Int) -> Date {
        calendar.date(byAdding: .month, value: months, to: Date()) ?? Date()
    }

    var body: some View {
        NumiBottomSheet(title: title, accessibilityPrefix: prefix,
                        dismissTitle: NumiLocalized.string("common.cancel"), confirmTitle: confirm,
                        onDismiss: { dismiss() }, onConfirm: { onSelect(selection); dismiss() }) {
            VStack {
                if let context {
                    Text(context).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                }
                if shortcuts {
                    NumiTabs(selection: Binding(
                        get: { offsets.first { calendar.isDate(selection, inSameDayAs: deadline($0)) } ?? 0 },
                        set: { selection = deadline($0) }
                    ), values: offsets, prefix: "goal.months.") { NumiLocalized.string("goal.months", $0) }
                }
                DatePicker(title, selection: $selection, in: earliest..., displayedComponents: .date)
                    .datePickerStyle(.graphical).labelsHidden()
                    .environment(\.locale, NumiLocalized.currentLocale)
            }
            .padding(.horizontal, NumiSpacing.s4)
        }
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(shortcuts ? 490 : 460), .large])
    }
}

struct NumiFormGroup<Content: View>: View {
    var heading: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let heading { Text(heading).numiSectionHeading().padding(.leading, 4) }
            VStack(spacing: 0, content: content)
                .padding(.horizontal, 16).padding(.vertical, 4)
                .numiCard()
        }
    }
}

struct NumiEditorContent<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16, content: content)
                .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(NumiColor.textPrimary)
        .background(NumiColor.surfacePage)
    }
}
