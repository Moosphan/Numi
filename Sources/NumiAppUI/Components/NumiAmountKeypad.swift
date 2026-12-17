import SwiftUI
import NumiCore
#if canImport(UIKit)
import UIKit
#endif

public struct NumiAmountKeypad: View {
    enum KeyStyle: String {
        case neutral
        case accent
        case dateAccent
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding private var state: MoneyInputState
    private let dateShortcutTitleOverride: String?
    private let dateShortcutAccessibilityKeyOverride: String?
    private let dateAccessorySystemImage: String
    private let inlineHeight: CGFloat?
    private let onDateShortcut: () -> Void

    public init(
        state: Binding<MoneyInputState>,
        dateShortcutTitle: String? = nil,
        dateShortcutAccessibilityKey: String? = nil,
        dateAccessorySystemImage: String = "calendar",
        inlineHeight: CGFloat? = nil,
        onDateShortcut: @escaping () -> Void = {}
    ) {
        self.inlineHeight = inlineHeight
        self._state = state
        self.dateShortcutTitleOverride = dateShortcutTitle
        self.dateShortcutAccessibilityKeyOverride = dateShortcutAccessibilityKey
        self.dateAccessorySystemImage = dateAccessorySystemImage
        self.onDateShortcut = onDateShortcut
    }

    public var body: some View {
        keypadGrid
            .sensoryFeedback(.selection, trigger: state.expression) { _, _ in !reduceMotion }
    }

    private var keypadGrid: some View {
        let dateShortcutTitle = resolvedDateShortcutTitle
        let keys = inlineHeight == nil ? [
            ["7", "8", "9", dateShortcutTitle],
            ["4", "5", "6", "-"],
            ["1", "2", "3", "+"],
            [".", "0", "delete.left", "="]
        ] : [
            ["7", "8", "9", "delete.left"],
            ["4", "5", "6", "+"],
            ["1", "2", "3", "-"],
            [".", "0", "00", "="]
        ]

        return VStack(spacing: NumiSpacing.s2) {
            ForEach(keys, id: \.self) { row in
                HStack(spacing: NumiSpacing.s2) {
                    ForEach(row, id: \.self) { key in
                        Button {
                            handle(key)
                        } label: {
                            keyLabel(key)
                                .frame(maxWidth: .infinity, minHeight: inlineHeight ?? 52)
                                .background(NumiPaper(fill: keyFill(key)))
                        }
                        .buttonStyle(NumiPressStyle(scale: 0.91))
                        .buttonRepeatBehavior(key == "delete.left" ? .enabled : .disabled)
                        .disabled(key == "." && Money.fractionDigits(for: state.currencyCode) == 0)
                        .accessibilityIdentifier("keypad.\(accessibilityKeyName(key))")
                        .accessibilityValue(accessibilityValue(for: key))
                    }
                }
            }
        }
    }

    private func keyFill(_ key: String) -> Color {
        if inlineHeight != nil {
            return ["delete.left", "+", "-", "="].contains(key) ? NumiColor.tabMark : NumiColor.surfaceCard
        }
        return keyStyle(for: key) == .dateAccent ? NumiColor.tabMark : NumiColor.surfaceCardSubtle
    }

    @ViewBuilder
    private func keyLabel(_ key: String) -> some View {
        if key == "delete.left" {
            PicnicIcon(name: "erase", size: 28)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(NumiLocalized.string("common.delete"))
        } else if key == resolvedDateShortcutTitle {
            HStack(spacing: 3) {
                Text(key)
                    .font(dateLabelFont(for: key))
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                if showsDateAccessoryIcon(for: key) {
                    NumiSymbol(systemName: dateAccessorySystemImage, size: 18)
                }
            }
            .frame(maxWidth: .infinity)
        } else if key == "00" {
            HStack(spacing: -6) {
                NumiHandwrittenDigit(value: "0")
                NumiHandwrittenDigit(value: "0")
            }.scaleEffect(0.88)
        } else if key == "." || Int(key) != nil {
            NumiHandwrittenDigit(value: key)
        } else {
            Text(key).font(NumiFont.title).foregroundStyle(NumiColor.textPrimary)
        }
    }

    func keyStyle(for key: String) -> KeyStyle {
        if key == resolvedDateShortcutTitle {
            return .dateAccent
        }
        if ["+", "-", "="].contains(key) {
            return .neutral
        }
        return .neutral
    }

    func showsDateAccessoryIcon(for key: String) -> Bool {
        guard key == resolvedDateShortcutTitle else { return false }
        switch resolvedDateShortcutAccessibilityKey {
        case "today", "yesterday", "dayBeforeYesterday":
            return true
        default:
            return false
        }
    }

    private func dateLabelFont(for key: String) -> Font {
        if showsDateAccessoryIcon(for: key) {
            return NumiFont.bodyStrong
        }
        return NumiFont.rounded(size: 15, weight: .semibold)
    }

    private func handle(_ key: String) {
        switch key {
        case "delete.left":
            state.apply(.delete)
        case "00":
            // Use the regular digit path twice to honor the remaining decimal precision.
            state.apply(.token("0"))
            state.apply(.token("0"))
        case resolvedDateShortcutTitle:
            onDateShortcut()
        default:
            state.apply(.token(key))
        }
    }

    private func accessibilityKeyName(_ key: String) -> String {
        if key == resolvedDateShortcutTitle {
            return "openDatePicker"
        }
        switch key {
        case "delete.left":
            return "delete"
        case ".":
            return "decimal"
        case "+":
            return "plus"
        case "-":
            return "minus"
        case "=":
            return "equals"
        default:
            return key
        }
    }

    private var resolvedDateShortcutTitle: String {
        dateShortcutTitleOverride ?? NumiLocalized.string("date.today")
    }

    var resolvedDateShortcutAccessibilityKey: String {
        if let dateShortcutAccessibilityKeyOverride {
            return dateShortcutAccessibilityKeyOverride
        }
        if dateShortcutTitleOverride == nil {
            return "today"
        }
        return "custom"
    }

    private func accessibilityValue(for key: String) -> String {
        let style = "style.\(keyStyle(for: key).rawValue)"
        guard key == resolvedDateShortcutTitle else {
            return style
        }
        return "\(style)|shortcut.\(resolvedDateShortcutAccessibilityKey)"
    }
}

struct NumiHandwrittenDigit: View {
    let value: String

    var body: some View {
        PicnicArt.image(value == "." ? "digitdot" : "digit" + value)
            .renderingMode(.template).resizable().scaledToFit()
            .frame(width: 23, height: 28).foregroundStyle(NumiColor.textPrimary)
            .accessibilityElement(children: .ignore).accessibilityLabel(value)
    }
}
