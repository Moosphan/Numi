import SwiftUI
import NumiCore

public struct NumiDatePickerRow: View {
    private let title: String?
    @Binding private var selectedDate: Date
    @State private var isCustomDatePresented = false
    private let accessibilityIdentifier: String
    private let calendar: Calendar

    public init(
        title: String? = nil,
        selectedDate: Binding<Date>,
        accessibilityIdentifier: String,
        calendar: Calendar = .current
    ) {
        self.title = title
        self._selectedDate = selectedDate
        self.accessibilityIdentifier = accessibilityIdentifier
        self.calendar = calendar
    }

    public var body: some View {
        Menu {
            shortcutButton(
                accessibilityKey: "today",
                title: NumiLocalized.string("date.today"),
                dayOffset: 0
            )
            shortcutButton(
                accessibilityKey: "yesterday",
                title: NumiLocalized.string("date.yesterday"),
                dayOffset: -1
            )
            shortcutButton(
                accessibilityKey: "dayBeforeYesterday",
                title: NumiLocalized.string("date.dayBeforeYesterday"),
                dayOffset: -2
            )
            Button {
                isCustomDatePresented = true
            } label: {
                Label(NumiLocalized.string("addRecordFlow.datePicker.title"), systemImage: "calendar")
            }
            .accessibilityIdentifier("dateShortcut.custom")
        } label: {
            HStack(spacing: NumiSpacing.s3) {
                Image(systemName: "calendar")
                    .font(NumiFont.rounded(size: 16, weight: .semibold))
                    .foregroundStyle(NumiColor.textTertiary)
                    .frame(width: 24)
                Text(title ?? NumiLocalized.string("record.date"))
                    .font(NumiFont.bodySmall)
                    .foregroundStyle(NumiColor.textSecondary)
                Spacer()
                Text(Self.displayText(for: selectedDate, calendar: calendar))
                    .font(NumiFont.bodyStrong)
                    .foregroundStyle(NumiColor.textPrimary)
                    .lineLimit(1)
                NumiSymbol(systemName: "chevron.up.chevron.down", size: 15)
                    .font(NumiFont.rounded(size: 12, weight: .semibold))
                    .foregroundStyle(NumiColor.textTertiary)
            }
            .padding(.horizontal, NumiSpacing.s4)
            .frame(minHeight: 44)
            .numiCard()
        }
        .buttonStyle(NumiPressStyle())
        .accessibilityIdentifier(accessibilityIdentifier)
        .numiSheet(isPresented: $isCustomDatePresented) {
            NavigationStack {
                DatePicker("record.date", selection: $selectedDate, displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.graphical)
                    .padding(NumiSpacing.s5)
                    .navigationTitle(NumiLocalized.string("addRecordFlow.datePicker.title"))
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(NumiLocalized.string("common.done")) {
                                isCustomDatePresented = false
                            }
                        }
                    }
                    #if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
            }
        }
    }

    public static func displayText(for date: Date, calendar: Calendar = .current) -> String {
        displayText(for: date, calendar: calendar, includesTime: true)
    }

    public static func displayText(
        for date: Date,
        calendar: Calendar = .current,
        includesTime: Bool
    ) -> String {
        if calendar.isDateInToday(date) {
            return NumiLocalized.string("date.today")
        }
        if calendar.isDateInYesterday(date) {
            return NumiLocalized.string("date.yesterday")
        }
        if let dayBeforeYesterday = calendar.date(byAdding: .day, value: -2, to: Date()),
           calendar.isDate(date, inSameDayAs: dayBeforeYesterday) {
            return NumiLocalized.string("date.dayBeforeYesterday")
        }

        let formatter = DateFormatter()
        formatter.locale = NumiLocalized.currentLocale
        formatter.setLocalizedDateFormatFromTemplate(includesTime ? "MMMdjm" : "MMMd")
        return formatter.string(from: date)
    }

    private func shortcutButton(accessibilityKey: String, title: String, dayOffset: Int) -> some View {
        Button {
            selectedDate = date(dayOffset: dayOffset)
        } label: {
            Label(title, systemImage: dayOffset == 0 ? "calendar.badge.clock" : "calendar")
        }
        .accessibilityIdentifier("dateShortcut.\(accessibilityKey)")
    }

    private func date(dayOffset: Int) -> Date {
        calendar.date(byAdding: .day, value: dayOffset, to: Date()) ?? Date()
    }
}

struct NumiRecordCalendar: View {
    @Binding var date: Date
    private let calendar = Calendar.current

    private var dayOffset: Binding<Int> {
        Binding(
            get: {
                calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()),
                                        to: calendar.startOfDay(for: date)).day ?? 1
            },
            set: { offset in
                if let day = calendar.date(byAdding: .day, value: offset, to: Date()) {
                    date = day
                }
            }
        )
    }

    var body: some View {
        VStack(spacing: 2) {
            NumiTabs(selection: dayOffset, values: [0, -1, -2], prefix: "dateShortcut.") { offset in
                NumiDatePickerRow.displayText(for: calendar.date(byAdding: .day, value: offset, to: Date()) ?? Date())
            }
            DatePicker("record.date", selection: $date, displayedComponents: [.date])
                .datePickerStyle(.graphical)
                .labelsHidden()
        }
        .padding(.horizontal, NumiSpacing.s3)
        .padding(.bottom, NumiSpacing.s3)
    }
}
