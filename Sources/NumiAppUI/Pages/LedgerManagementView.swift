import SwiftUI
import NumiCore

// MARK: - Ledger Draft

public struct LedgerDraft: Identifiable {
    public var id: UUID?
    public var name: String
    public var currencyCode: String

    public init(id: UUID? = nil, name: String, currencyCode: String) {
        self.id = id
        self.name = name
        self.currencyCode = currencyCode
    }

    static func new(currencyCode: String) -> LedgerDraft {
        LedgerDraft(id: nil, name: "", currencyCode: currencyCode)
    }

    static func existing(_ ledger: Ledger) -> LedgerDraft {
        LedgerDraft(id: ledger.id, name: ledger.name, currencyCode: ledger.currencyCode)
    }

    var isNew: Bool { id == nil }
}

// MARK: - Ledger Management View

public struct LedgerManagementView: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    @ObservedObject private var membership = MembershipController.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sorting = false
    @State private var archiveTarget: Ledger?
    @State private var confirmArchive = false
    @State private var saveFailed = false
    @State private var editingDraft: LedgerDraft?
    @State private var pendingDelete: Ledger?
    @State private var showDeleteConfirm = false
    @State private var membershipPaywallContext: MembershipPaywallContext?

    private let ledgers: [Ledger]
    private let transactionCounts: [UUID: Int]
    private let currentLedgerID: UUID
    private let onCreate: (LedgerDraft) -> Void
    private let onUpdate: (Ledger, LedgerDraft) -> Void
    private let onDelete: (Ledger) -> Void
    private let onReorder: ([UUID], [UUID]) throws -> Void
    private let onArchive: (Ledger) throws -> Void
    private let onSelect: (Ledger) -> Void

    public init(
        ledgers: [Ledger],
        transactionCounts: [UUID: Int] = [:],
        currentLedgerID: UUID,
        onCreate: @escaping (LedgerDraft) -> Void = { _ in },
        onUpdate: @escaping (Ledger, LedgerDraft) -> Void = { _, _ in },
        onDelete: @escaping (Ledger) -> Void = { _ in },
        onReorder: @escaping ([UUID], [UUID]) throws -> Void,
        onArchive: @escaping (Ledger) throws -> Void,
        onSelect: @escaping (Ledger) -> Void = { _ in }
    ) {
        self.ledgers = ledgers
        self.transactionCounts = transactionCounts
        self.currentLedgerID = currentLedgerID
        self.onCreate = onCreate
        self.onUpdate = onUpdate
        self.onDelete = onDelete
        self.onReorder = onReorder
        self.onArchive = onArchive
        self.onSelect = onSelect
    }

    public var body: some View {
        let active = ledgers.activeLedgers
        let archived = ledgers.filter(\.isArchived).sorted { ($0.archivedAt ?? .distantPast) > ($1.archivedAt ?? .distantPast) }
        ScrollView {
            VStack(alignment: .leading, spacing: NumiSpacing.s4) {
                VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                    HStack {
                        Text(NumiLocalized.string("ledger.section")).numiSectionHeading()
                        Spacer()
                        if active.count > 1 {
                            Button(NumiLocalized.string(sorting ? "common.done" : "ledger.sort")) {
                                withAnimation(NumiMotion.feedback(reduce: reduceMotion)) { sorting.toggle() }
                            }
                            .font(NumiFont.bodyStrong)
                            .frame(minHeight: 44)
                            .buttonStyle(NumiPressStyle())
                            .accessibilityIdentifier("ledger.sort")
                        }
                    }
                    ledgerCard(active)
                }
                if !archived.isEmpty {
                    VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                        Text(NumiLocalized.string("ledger.archived")).numiSectionHeading()
                        ledgerCard(archived)
                    }
                }
                Text(NumiLocalized.string("ledger.info"))
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                MembershipLimitNotice(request: creationRequest)
            }
            .animation(NumiMotion.feedback(reduce: reduceMotion), value: active.map(\.id))
            .onChange(of: active.count) { _, count in
                if count < 2 { sorting = false }
            }
            .padding(.horizontal, NumiSpacing.s5)
            .padding(.top, NumiSpacing.s4)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .background(NumiColor.surfacePage)
        .navigationTitle(NumiLocalized.string("ledger.title"))
        .modifier(LargeTitleNavigationChrome())
        .tint(NumiColor.accentDeep)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: {
                    NumiSymbol(systemName: "xmark", size: 20)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(NumiLocalized.string("common.close"))
                .accessibilityIdentifier("ledger.close")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    startCreatingLedger()
                } label: {
                    NumiSymbol(systemName: "plus", size: 22)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(NumiLocalized.string("ledger.new"))
                .accessibilityIdentifier("button.addLedger")
            }
        }
        .numiSheet(item: $editingDraft) { draft in
            LedgerFormSheet(
                draft: draft,
                creation: draft.isNew ? creationRequest : nil,
                existingNames: ledgers.filter { $0.id != draft.id }.map(\.name)
            ) { saved in
                if saved.isNew {
                    onCreate(saved)
                } else if let ledger = active.first(where: { $0.id == saved.id }) {
                    onUpdate(ledger, saved)
                }
                editingDraft = nil
            }
            .presentationDetents([.medium])
        }
        .membershipPaywall(context: $membershipPaywallContext)
        .numiPrompt(NumiLocalized.string("ledger.saveFailed"), isPresented: $saveFailed)
        .numiPrompt(
            NumiLocalized.string(restoring ? "ledger.restoreTitle" : "ledger.archiveTitle",
                                 archiveTarget?.localizedDisplayName ?? ""),
            isPresented: $confirmArchive,
            message: NumiLocalized.string(restoring ? "ledger.restoreHint" : "ledger.archiveHint"),
            confirm: NumiLocalized.string(restoring ? "ledger.restore" : "ledger.archive"),
            icon: restoring ? "restore" : "sticker17", identifier: "ledger.confirmArchive",
            onCancel: { archiveTarget = nil }
        ) {
            guard let target = archiveTarget else { return }
            archiveTarget = nil
            do { try onArchive(target) } catch { saveFailed = true }
        }
        .numiPrompt(
            NumiLocalized.string("ledger.delete.confirm"), isPresented: $showDeleteConfirm,
            message: pendingDelete.map {
                NumiLocalized.string("ledger.delete.msg", $0.localizedDisplayName, transactionCounts[$0.id] ?? 0)
            },
            confirm: NumiLocalized.string("common.delete"), destructive: true,
            onCancel: { pendingDelete = nil }
        ) {
            if let ledger = pendingDelete {
                onDelete(ledger)
                pendingDelete = nil
            }
        }
    }

    private var restoring: Bool { archiveTarget?.isArchived == true }

    private func requestArchiveChange(_ ledger: Ledger) {
        archiveTarget = ledger
        confirmArchive = true
    }

    private func ledgerCard(_ books: [Ledger]) -> some View {
        let ids = books.map(\.id)
        return VStack(spacing: 0) {
            ForEach(Array(books.enumerated()), id: \.element.id) { index, book in
                ledgerRow(book, index: index, ids: ids)
                if index < books.count - 1 {
                    NumiInsetDivider(leadingInset: 36 + NumiSpacing.s3)
                }
            }
        }
        .numiCard()
    }

    private func moveButton(_ ledger: Ledger, index: Int, ids: [UUID], up: Bool) -> some View {
        let destination = index + (up ? -1 : 1)
        let enabled = ids.indices.contains(index) && ids.indices.contains(destination)
        return Button {
            guard enabled else { return }
            var updated = ids
            updated.swapAt(index, destination)
            do { try onReorder(updated, ids) } catch { saveFailed = true }
        } label: {
            NumiSymbol(systemName: "chevron.down", size: 18)
                .rotationEffect(.degrees(up ? 180 : 0))
                .foregroundStyle(NumiColor.accentDeep)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(NumiPressStyle())
        .opacity(enabled ? 1 : 0.25)
        .disabled(!enabled)
        .accessibilityLabel(NumiLocalized.string(up ? "ledger.moveUp" : "ledger.moveDown", ledger.localizedDisplayName))
        .accessibilityIdentifier(up ? "ledger.moveUp" : "ledger.moveDown")
    }

    private var creationRequest: MembershipFeatureRequest { .createLedger(currentCount: ledgers.count) }

    private func startCreatingLedger() {
        switch membership.decision(for: creationRequest) {
        case .granted:
            editingDraft = .new(currencyCode: "CNY")
        case .blocked(let context):
            membershipPaywallContext = context
        }
    }

    @ViewBuilder
    private func ledgerRow(_ ledger: Ledger, index: Int, ids: [UUID]) -> some View {
        let isCurrent = ledger.id == currentLedgerID
        let count = transactionCounts[ledger.id] ?? 0

        HStack(spacing: NumiSpacing.s3) {
            HStack(spacing: NumiSpacing.s3) {
                if ledger.isArchived {
                    NumiSymbol(systemName: "tray", size: 22)
                        .numiIconTile(tint: NumiColor.textTertiary, fill: NumiColor.surfaceCardSubtle)
                } else {
                    NumiLedgerIcon(current: isCurrent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: NumiSpacing.s1) {
                        Text(ledger.localizedDisplayName)
                            .font(NumiFont.bodyStrong)
                            .foregroundStyle(NumiColor.textPrimary)
                        if isCurrent {
                            Text(NumiLocalized.string("ledger.current")).numiBadge()
                        }
                    }
                    Text("\(ledger.currencyCode) · \(NumiLocalized.string("insight.transaction.count", count))")
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textTertiary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if !isCurrent && !ledger.isArchived && !sorting { onSelect(ledger) }
            }
            if ledger.isArchived {
                Button(NumiLocalized.string("ledger.restore")) { requestArchiveChange(ledger) }
                    .font(NumiFont.bodyStrong)
                    .frame(minHeight: 44)
                    .buttonStyle(NumiPressStyle())
                    .accessibilityIdentifier("ledger.restore")
                    .accessibilityValue(ledger.localizedDisplayName)
            } else if sorting {
                HStack(spacing: 0) {
                    moveButton(ledger, index: index, ids: ids, up: true)
                    moveButton(ledger, index: index, ids: ids, up: false)
                }
            } else {
                options(ledger, isCurrent: isCurrent, canDelete: ids.count > 1)
            }
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.vertical, NumiSpacing.s2)
    }

    private func options(_ ledger: Ledger, isCurrent: Bool, canDelete: Bool) -> some View {
        Menu {
            if !isCurrent {
                Button {
                    onSelect(ledger)
                } label: {
                    Label(NumiLocalized.string("ledger.switch"), picnicSymbol: "arrow.left.arrow.right")
                }
            }
            Button {
                editingDraft = .existing(ledger)
            } label: {
                Label(NumiLocalized.string("common.edit"), picnicSymbol: "pencil")
            }
            if !isCurrent {
                Button {
                    requestArchiveChange(ledger)
                } label: {
                    Label(NumiLocalized.string("ledger.archive"), picnicSymbol: "tray")
                }
            }
            if canDelete {
                Button(role: .destructive) {
                    pendingDelete = ledger
                    showDeleteConfirm = true
                } label: {
                    Label(NumiLocalized.string("common.delete"), picnicSymbol: "trash")
                }
            }
        } label: {
            NumiSymbol(systemName: "ellipsis.circle", size: 23)
                .foregroundStyle(NumiColor.textTertiary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(NumiLocalized.string("ledger.options"))
        .accessibilityValue(ledger.localizedDisplayName)
        .buttonStyle(NumiPressStyle())
    }
}

// MARK: - Ledger Form Sheet

private struct LedgerFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: LedgerDraft
    @State private var showCurrencyPicker = false

    @State private var paywall: MembershipPaywallContext?
    private let creation: MembershipFeatureRequest?
    private let existingNames: [String]
    private let onSave: (LedgerDraft) -> Void

    init(draft: LedgerDraft, creation: MembershipFeatureRequest?, existingNames: [String], onSave: @escaping (LedgerDraft) -> Void) {
        self._draft = State(initialValue: draft)
        self.creation = creation
        self.existingNames = existingNames
        self.onSave = onSave
    }

    private var isValid: Bool {
        let trimmed = draft.name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }
        return !existingNames.contains(trimmed)
    }

    private var currencyDisplayName: String {
        CurrencyDefinition.common.first { $0.code == draft.currencyCode }?.name ?? draft.currencyCode
    }

    var body: some View {
        NavigationStack {
            NumiForm {
                Section(NumiLocalized.string("account.name")) {
                    TextField(NumiLocalized.string("ledger.name.placeholder"), text: $draft.name)
                        .accessibilityIdentifier("input.ledgerName")
                        .font(NumiFont.body)
                }

                Section(NumiLocalized.string("ledger.currency")) {
                    Button {
                        showCurrencyPicker = true
                    } label: {
                        HStack {
                            Text(NumiLocalized.string("ledger.currency"))
                                .foregroundStyle(NumiColor.textPrimary)
                            Spacer()
                            Text("\(draft.currencyCode) \(currencyDisplayName)")
                                .foregroundStyle(NumiColor.textTertiary)
                            NumiSymbol(systemName: "chevron.right", size: 15)
                                .foregroundStyle(NumiColor.textTertiary)
                        }
                    }
                    .buttonStyle(NumiPressStyle())
                }

                if !isValid && !draft.name.trimmingCharacters(in: .whitespaces).isEmpty {
                    Section {
                        Text(NumiLocalized.string("ledger.name.exists"))
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.negativeText)
                    }
                }
            }
            .navigationTitle(draft.isNew ? Text(NumiLocalized.string("ledger.new")) : Text(NumiLocalized.string("ledger.edit")))
#if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
#endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NumiLocalized.string("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    MembershipSaveButton(title: NumiLocalized.string("common.save"), creation: creation, paywall: $paywall) {
                        draft.name = draft.name.trimmingCharacters(in: .whitespaces)
                        onSave(draft)
                    }
                    .disabled(!isValid)
                    .accessibilityIdentifier("action.saveLedger")
                }
            }
            .membershipPaywall(context: $paywall, returnToDraft: true)
            .numiSheet(isPresented: $showCurrencyPicker) {
                NavigationStack {
                    List(CurrencyDefinition.common, id: \.code) { currency in
                        Button {
                            draft.currencyCode = currency.code
                            showCurrencyPicker = false
                        } label: {
                            HStack {
                                Text("\(currency.symbol) \(currency.name)")
                                    .foregroundStyle(NumiColor.textPrimary)
                                Spacer()
                                Text(currency.code)
                                    .foregroundStyle(NumiColor.textTertiary)
                                if currency.code == draft.currencyCode {
                                    NumiSymbol(systemName: "checkmark", size: 22)
                                        .foregroundStyle(NumiColor.accentDeep)
                                }
                            }
                        }
                        .buttonStyle(NumiPressStyle())
                    }
                    .navigationTitle(NumiLocalized.string("ledger.select.currency"))
#if os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
#endif
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(NumiLocalized.string("common.cancel")) { showCurrencyPicker = false }
                        }
                    }
                }
                .presentationDetents([.medium, .large])
            }
        }
    }
}
