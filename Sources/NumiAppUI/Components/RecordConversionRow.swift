import SwiftUI
import NumiCore

struct RecordConversionRow: View {
    let transaction: NumiCore.Transaction
    let currency: String
    let history: ExchangeRateHistory?
    let save: RecordDetailView.ConversionAction?
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var editing: ConversionDraft?

    var body: some View {
        let conversion = LedgerConversion(transaction, currencyCode: currency, history: history)
        VStack(alignment: .leading, spacing: NumiSpacing.s1) {
            HStack(spacing: NumiSpacing.s2) {
                PicnicIcon(name: "globe", size: 22)
                Text(NumiLocalized.string("fx.ledger", currency))
                    .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                Spacer(minLength: 0)
                if let amount = conversion.amount {
                    Text(privacy.display(amount))
                        .font(NumiFont.bodyStrong)
                        .accessibilityIdentifier("detail.convertedAmount")
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack { source(conversion).fixedSize(); Spacer(); action.fixedSize() }
                VStack(alignment: .leading, spacing: 0) { source(conversion); action }
            }
        }
        .foregroundStyle(NumiColor.textPrimary)
        .padding(.horizontal, NumiSpacing.s3)
        .padding(.top, NumiSpacing.s3)
        .padding(.bottom, privacy.isHidden ? NumiSpacing.s3 : NumiSpacing.s1)
        .background(NumiPaper(fill: NumiColor.surfaceCardSubtle))
        .animation(NumiMotion.feedback(reduce: reduce), value: conversion)
        .numiSheet(item: $editing) { draft in
            if let save, !privacy.isHidden {
                ConversionEditor(draft: draft, save: save)
            }
        }
    }

    @ViewBuilder private var action: some View {
        if save != nil && !privacy.isHidden {
            Button {
                editing = ConversionDraft(record: transaction, currency: currency)
            } label: {
                HStack(spacing: NumiSpacing.s1) {
                    PicnicIcon(name: "pen", size: 17)
                    Text(NumiLocalized.string("fx.adjust")).font(NumiFont.bodySmall)
                }
                .foregroundStyle(NumiColor.accentDeep)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(NumiPressStyle())
            .accessibilityIdentifier("detail.adjustConversion")
        }
    }

    private func source(_ conversion: LedgerConversion) -> some View {
        let label: String
        switch conversion {
        case .fixed: label = NumiLocalized.string("fx.fixed")
        case .historical(_, let date):
            label = NumiLocalized.string("fx.historical", date.numiFormatted(.dateTime.year().month().day()))
        case .unavailable: label = NumiLocalized.string("fx.missing")
        case .original: label = ""
        }
        return Text(label).font(NumiFont.footnote)
            .foregroundStyle(conversion == .unavailable ? NumiColor.negativeText : NumiColor.textSecondary)
            .accessibilityIdentifier("detail.conversionSource")
    }
}

private struct ConversionDraft: Identifiable {
    let record: NumiCore.Transaction
    let currency: String
    var id: UUID { record.id }
}

private struct ConversionEditor: View {
    let draft: ConversionDraft
    let save: RecordDetailView.ConversionAction
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @State private var input = ""
    @State private var failed = false
    @State private var removing = false
    @FocusState private var focused: Bool

    private var amount: Money? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = try? Money(decimalString: text, currencyCode: draft.currency),
              value.minorUnits > 0 else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NumiSpacing.s4) {
                    HStack {
                        NumiCompanion(.searching, size: 60)
                        VStack(alignment: .leading, spacing: NumiSpacing.s1) {
                            Text(NumiLocalized.string("fx.original", draft.record.amount.currencyCode))
                                .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                            Text(privacy.display(draft.record.amount)).font(NumiFont.amount)
                        }
                    }
                    if let fixed = draft.record.convertedAmountAtRecord {
                        Text(NumiLocalized.string("fx.current", privacy.display(fixed)))
                            .font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
                    }
                    HStack {
                        Text(draft.currency).font(NumiFont.bodyStrong)
                        TextField(NumiLocalized.string("fx.amount"), text: $input)
                            .focused($focused)
                            .textFieldStyle(.plain)
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .accessibilityIdentifier("conversion.input")
                    }
                    .padding(.horizontal, NumiSpacing.s3)
                    .numiField(active: focused)
                    Text(NumiLocalized.string(!input.isEmpty && amount == nil ? "fx.invalid" : "fx.scope"))
                        .font(NumiFont.bodySmall)
                        .foregroundStyle(!input.isEmpty && amount == nil ? NumiColor.negativeText : NumiColor.textSecondary)
                    Button(NumiLocalized.string("fx.save")) {
                        if let amount { apply(amount) }
                    }
                    .buttonStyle(NumiActionStyle(icon: "check"))
                    .disabled(amount == nil || amount == draft.record.convertedAmountAtRecord)
                    .accessibilityIdentifier("conversion.save")
                    if draft.record.convertedAmountAtRecord != nil {
                        Button(NumiLocalized.string("fx.revert")) {
                            focused = false
                            removing = true
                        }
                        .buttonStyle(NumiActionStyle(primary: false, icon: "restore"))
                        .accessibilityIdentifier("conversion.revert")
                    }
                }
                .foregroundStyle(NumiColor.textPrimary)
                .padding(NumiSpacing.s5)
            }
            .background(NumiColor.surfacePage)
            .navigationTitle(NumiLocalized.string("fx.adjust"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }
                        .accessibilityIdentifier("conversion.cancel")
                }
            }
            .numiPrompt(NumiLocalized.string("fx.revert"), isPresented: $removing,
                        message: NumiLocalized.string("fx.revert.note"), confirm: NumiLocalized.string("fx.revert"),
                        icon: "restore", identifier: "conversion.confirmRevert", action: { apply(nil) })
            .numiPrompt(NumiLocalized.string("fx.failed"), isPresented: $failed, icon: "alert")
        }
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(435), .large])
    }

    private func apply(_ value: Money?) {
        guard !privacy.isHidden else { return }
        do {
            try save(draft.record, draft.currency, value)
            dismiss()
        } catch {
            focused = false
            failed = true
        }
    }
}
