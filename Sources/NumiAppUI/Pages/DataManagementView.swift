import SwiftUI
import UniformTypeIdentifiers
import NumiCore

// MARK: - Share URL Wrapper

private struct ShareableURL: Identifiable {
    let id = UUID()
    let url: URL
}

private func localizedImportErrorDetail(_ error: Error) -> String {
    guard let validationError = error as? SnapshotImportValidationError else {
        return error.localizedDescription
    }

    switch validationError {
    case .invalidBackupPreferences:
        return NumiLocalized.string("nm.restore.invalidSettings")
    case .duplicateIdentifier:
        return NumiLocalized.string("nm.restore.duplicate")
    case .convertedAmountCurrencyMismatch:
        return NumiLocalized.string("io.import.error.converted.amount.currency.mismatch")
    }
}

// MARK: - Data Management View

public struct DataManagementView: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    private let exportSnapshot: () -> BookkeepingSnapshot
    private let importSnapshot: (BookkeepingSnapshot) throws -> Void
    private let csvComparisonRecords: (() -> [NumiCore.Transaction])?
    private let appendTransactions: ([NumiCore.Transaction]) throws -> Void
    private let recoveryPointService: ImportRecoveryPointService
    private let currentLedgerID: UUID?

    @State private var showImportJSON = false
    @State private var showImportCSV = false
    @State private var readingStatement = false
    @State private var showCSVImportReview = false
    @State private var csvImportDocument: CSVImportDocument?
    @State private var csvImportSnapshot: BookkeepingSnapshot?
    @State private var csvImportLedger: Ledger?
    @State private var hasImportRecoveryPoint: Bool
    @State private var review: RestoreReview?
    @State private var shareURL: ShareableURL?
    @State private var toast: NumiToastMessage?

    public init(
        exportSnapshot: @escaping () -> BookkeepingSnapshot,
        importSnapshot: @escaping (BookkeepingSnapshot) throws -> Void,
        appendTransactions: @escaping ([NumiCore.Transaction]) throws -> Void,
        csvComparisonRecords: (() -> [NumiCore.Transaction])? = nil,
        currentLedgerID: UUID? = nil,
        recoveryPointService: ImportRecoveryPointService = .shared
    ) {
        self.exportSnapshot = exportSnapshot
        self.importSnapshot = importSnapshot
        self.appendTransactions = appendTransactions
        self.csvComparisonRecords = csvComparisonRecords
        self.currentLedgerID = currentLedgerID
        self.recoveryPointService = recoveryPointService
        _hasImportRecoveryPoint = State(initialValue: recoveryPointService.hasRecoveryPoint)
    }

    public var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NumiSpacing.s5) {
                    exportSection
                    importSection
                }
                .padding(NumiSpacing.s5)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("scroll.dataManagement")
            .background(NumiColor.surfacePage)
            .navigationTitle(NumiLocalized.string("io.title"))
            .modifier(LargeTitleNavigationChrome())

            NumiToastOverlay(message: $toast)
        }
        .disabled(readingStatement)
        .overlay { if readingStatement { ProgressView().padding(NumiSpacing.s4).numiCard() } }
        .sheet(item: $shareURL) { item in
#if canImport(UIKit)
            NumiShareSheet(items: [item.url]) {
                toast = NumiToastMessage(NumiLocalized.string( "io.saved"))
            }
#endif
        }
        .numiSheet(item: $review) { item in
            RestoreReviewSheet(review: item, cancel: { review = nil }) {
                review = nil
                confirmImport(item)
            }
        }
        .numiSheet(isPresented: $showCSVImportReview) {
            if let csvImportDocument, let csvImportSnapshot, let csvImportLedger {
                CSVImportReviewSheet(
                    document: csvImportDocument,
                    ledger: csvImportLedger,
                    snapshot: csvImportSnapshot,
                    onImport: importCSVTransactions
                )
            }
        }
    }

    // MARK: - Export Section

    private var exportSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("io.export"))
                .numiSectionHeading()

            VStack(spacing: 0) {
                // Export JSON
                Button {
                    exportJSON()
                } label: {
                    exportRow(
                        icon: "doc.text",
                        title: NumiLocalized.string( "io.export.json"),
                        subtitle: NumiLocalized.string( "io.export.json.desc")
                    )
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityIdentifier("io.export.json")

                NumiInsetDivider(leadingInset: 48)

                // Export CSV
                Button {
                    exportCSV()
                } label: {
                    exportRow(
                        icon: "tablecells",
                        title: NumiLocalized.string( "io.export.csv"),
                        subtitle: NumiLocalized.string( "io.export.csv.desc")
                    )
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityIdentifier("io.export.csv")
            }
            .numiCard()
        }
    }

    // MARK: - Import Section

    private var importSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("io.import"))
                .numiSectionHeading()

            VStack(spacing: 0) {
                // Import JSON
                Button {
                    showImportJSON = true
                } label: {
                    exportRow(
                        icon: "square.and.arrow.down",
                        title: NumiLocalized.string( "io.import.json"),
                        subtitle: NumiLocalized.string( "io.import.json.desc")
                    )
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityIdentifier("io.import.json")
                .fileImporter(
                    isPresented: $showImportJSON,
                    allowedContentTypes: [.json]
                ) { result in
                    handleImport(result)
                }

                NumiInsetDivider(leadingInset: 48)

                Button {
                    #if DEBUG
                    let env = ProcessInfo.processInfo.environment
                    if let id = env["NUMI_UI_TEST_STORE_ID"], UUID(uuidString: id) != nil,
                       let csv = env["NUMI_UI_TEST_STATEMENT"] {
                        let url = FileManager.default.temporaryDirectory.appendingPathComponent(id + ".csv")
                        do {
                            try csv.write(to: url, atomically: true, encoding: .utf8)
                            handleCSVImport(.success(url))
                        } catch { handleCSVImport(.failure(error)) }
                        return
                    }
                    #endif
                    showImportCSV = true
                } label: {
                    exportRow(
                        icon: "tablecells.badge.ellipsis",
                        title: NumiLocalized.string("io.import.csv"),
                        subtitle: NumiLocalized.string("io.import.csv.desc")
                    )
                }
                .buttonStyle(NumiPressStyle())
                .accessibilityIdentifier("io.import.csv")
                .fileImporter(
                    isPresented: $showImportCSV,
                    allowedContentTypes: [.commaSeparatedText, UTType(filenameExtension: "xlsx")].compactMap { $0 }
                ) { result in
                    handleCSVImport(result)
                }

                NumiInsetDivider(leadingInset: 48)

                Button {
                    reviewImport(.recoveryPoint) { try recoveryPointService.load() }
                } label: {
                    exportRow(
                        icon: "arrow.uturn.backward.circle",
                        title: NumiLocalized.string("io.import.restore.previous"),
                        subtitle: NumiLocalized.string("io.import.restore.previous.desc")
                    )
                }
                .buttonStyle(NumiPressStyle())
                .disabled(!hasImportRecoveryPoint)
                .accessibilityIdentifier("io.import.restorePrevious")
            }
            .numiCard()

            Text(NumiLocalized.string("io.import.warning"))
                .font(NumiFont.footnote)
                .foregroundStyle(NumiColor.textTertiary)
        }
    }

    // MARK: - Helpers

    private func exportRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: NumiSpacing.s3) {
            NumiSymbol(systemName: icon, size: 25)
                .numiIconTile()

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(NumiFont.rounded(size: 17, weight: .medium))
                    .foregroundStyle(NumiColor.textPrimary)
                Text(subtitle)
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textTertiary)
            }

            Spacer()

            NumiSymbol(systemName: "chevron.right", size: 15)
                .foregroundStyle(NumiColor.textTertiary)
        }
        .padding(.horizontal, NumiSpacing.s4)
        .padding(.vertical, 14)
    }

    private func exportJSON() {
        let snapshot: BookkeepingSnapshot
        do { snapshot = try LedgerBackup().capture(exportSnapshot()) }
        catch {
            toast = NumiToastMessage(localizedImportErrorDetail(error), isError: true)
            return
        }
        let result = BackupService.shared.exportJSON(snapshot: snapshot)
        switch result {
        case .success(let url):
            shareURL = ShareableURL(url: url)
        case .failure(let error):
            toast = NumiToastMessage(error.displayMessage, isError: true)
        }
    }

    private func exportCSV() {
        let snapshot = exportSnapshot()
        let result = BackupService.shared.exportCSV(snapshot: snapshot)
        switch result {
        case .success(let url):
            shareURL = ShareableURL(url: url)
        case .failure(let error):
            toast = NumiToastMessage(error.displayMessage, isError: true)
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            reviewImport(.json) {
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                return try BackupService.shared.importJSON(from: url)
            }
        case .failure(let error):
            toast = NumiToastMessage(NumiLocalized.string("io.import.file.fail", error.localizedDescription), isError: true)
        }
    }

    private func reviewImport(_ source: RestoreReview.Source, read: () throws -> BookkeepingSnapshot) {
        do {
            review = try RestoreReview(source: source, incoming: read(), current: LedgerBackup().capture(exportSnapshot()))
        } catch { showImportError(error) }
    }

    private func confirmImport(_ item: RestoreReview) {
        do {
            let backup = LedgerBackup()
            if item.source == .recoveryPoint {
                try backup.restore(item.incoming, writeLedger: importSnapshot)
                try recoveryPointService.discard()
                hasImportRecoveryPoint = false
                toast = NumiToastMessage(NumiLocalized.string("io.import.restore.success"))
            } else {
                try recoveryPointService.save(backup.capture(exportSnapshot()))
                hasImportRecoveryPoint = true
                try backup.restore(item.incoming, writeLedger: importSnapshot)
                toast = NumiToastMessage(NumiLocalized.string("io.import.success.withRecovery", item.incoming.transactions.count))
            }
        } catch { showImportError(error) }
    }

    private func showImportError(_ error: Error) {
        let message = (error as? ImportRecoveryPointError)?.displayMessage
            ?? NumiLocalized.string("io.import.fail", localizedImportErrorDetail(error))
        toast = NumiToastMessage(message, isError: true)
    }

    private func handleCSVImport(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else {
            if case .failure(let error) = result, (error as? CocoaError)?.code != .userCancelled {
                toast = NumiToastMessage(NumiLocalized.string("io.import.file.fail", error.localizedDescription), isError: true)
            }
            return
        }
        readingStatement = true
        Task { @MainActor in
            defer { readingStatement = false }
            do {
                let document = try await Task.detached(priority: .userInitiated) {
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    let xlsx = url.pathExtension.lowercased() == "xlsx"
                    if xlsx, let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 20 * 1024 * 1024 {
                        throw WalletWorkbookError.tooLarge
                    }
                    let data = try Data(contentsOf: url, options: .mappedIfSafe)
                    if xlsx { return try CSVImportDocument(walletWorkbook: data) }
                    let gb = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                        CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
                    guard let csv = String(data: data, encoding: .utf8) ?? String(data: data, encoding: gb) else {
                        throw CSVImportDocumentError.missingHeader
                    }
                    return try CSVImportDocument(csv: csv)
                }.value
                var snapshot = exportSnapshot()
                // Also compare against deleted IDs, which remain reserved in the database.
                if let csvComparisonRecords { snapshot.transactions = csvComparisonRecords() }
                guard let targetLedger = CSVImportTargetLedger.resolve(
                    currentLedgerID: currentLedgerID, from: snapshot.ledgers
                ) else {
                    toast = NumiToastMessage(NumiLocalized.string("io.import.csv.no.ledger"), isError: true)
                    return
                }
                csvImportDocument = document
                csvImportSnapshot = snapshot
                csvImportLedger = targetLedger
                showCSVImportReview = true
            } catch WalletWorkbookError.tooLarge {
                toast = NumiToastMessage(NumiLocalized.string("nm.xlsx.limit"), isError: true)
            } catch WalletWorkbookError.ambiguous {
                toast = NumiToastMessage(NumiLocalized.string("nm.xlsx.multiple"), isError: true)
            } catch {
                let message = url.pathExtension.lowercased() == "xlsx" ? NumiLocalized.string("nm.xlsx.failed")
                    : NumiLocalized.string("io.import.csv.file.fail", error.localizedDescription)
                toast = NumiToastMessage(message, isError: true)
            }
        }
    }

    private func importCSVTransactions(_ transactions: [NumiCore.Transaction]) {
        let currentSnapshot: BookkeepingSnapshot
        do {
            currentSnapshot = try LedgerBackup().capture(exportSnapshot())
            try recoveryPointService.save(currentSnapshot)
        } catch let error as ImportRecoveryPointError {
            toast = NumiToastMessage(error.displayMessage, isError: true)
            return
        } catch {
            toast = NumiToastMessage(NumiLocalized.string("io.import.fail", localizedImportErrorDetail(error)), isError: true)
            return
        }

        do {
            try appendTransactions(transactions)
            hasImportRecoveryPoint = true
            toast = NumiToastMessage(NumiLocalized.string("io.import.csv.success", transactions.count))
        } catch {
            let importError = error
            do {
                try importSnapshot(currentSnapshot)
                try recoveryPointService.discard()
                hasImportRecoveryPoint = false
                toast = NumiToastMessage(NumiLocalized.string("io.import.rollback.success", localizedImportErrorDetail(importError)), isError: true)
            } catch {
                toast = NumiToastMessage(NumiLocalized.string("io.import.fail", localizedImportErrorDetail(error)), isError: true)
            }
        }
    }

}

// MARK: - Backup View

public struct BackupView: View {
    @ObservedObject private var themeController = NumiThemeController.shared
    private let exportSnapshot: () -> BookkeepingSnapshot
    private let importSnapshot: (BookkeepingSnapshot) throws -> Void

    @ObservedObject private var membership = MembershipController.shared
    @State private var backupPassword = ""
    @State private var restorePassword = ""
    @State private var pendingRestore: RestoreReview?
    @State private var pendingPassword = ""
    @State private var undoAvailable = FileManager.default.fileExists(atPath: BackupService.recoveryURL.path)
    @State private var confirmErase = false
    @State private var showRestoreFile = false
    @State private var shareURL: ShareableURL?
    @State private var toast: NumiToastMessage?
    @State private var membershipPaywallContext: MembershipPaywallContext?
    @AppStorage("app.backup.reminder.enabled") private var isBackupReminderEnabled = false
    @AppStorage("app.backup.reminder.intervalDays") private var backupReminderIntervalDays = 14
    @AppStorage("app.backup.reminder.lastBackupAt") private var lastBackupTimestamp = 0.0

    public init(
        exportSnapshot: @escaping () -> BookkeepingSnapshot,
        importSnapshot: @escaping (BookkeepingSnapshot) throws -> Void
    ) {
        self.exportSnapshot = exportSnapshot
        self.importSnapshot = importSnapshot
    }

    public var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NumiSpacing.s5) {
                    createBackupSection
                    backupReminderSection
                    restoreBackupSection
                    AutomaticBackupSection(export: exportSnapshot, share: { shareURL = ShareableURL(url: $0) },
                                           restore: { handleRestore(.success($0), password: $1) },
                                           didCreate: { toast = NumiToastMessage(NumiLocalized.string("auto.verified")) },
                                           paywall: { membershipPaywallContext = $0 })
                }
                .padding(NumiSpacing.s5)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("scroll.backupManagement")
            .background(NumiColor.surfacePage)
            .navigationTitle(NumiLocalized.string("backup.title"))
            .modifier(LargeTitleNavigationChrome())

            NumiToastOverlay(message: $toast)
        }
        .sheet(item: $shareURL) { item in
#if canImport(UIKit)
            NumiShareSheet(items: [item.url])
#endif
        }
        .numiSheet(item: $pendingRestore, onDismiss: { pendingPassword = "" }) { item in
            RestoreReviewSheet(review: item, cancel: { pendingRestore = nil }) {
                pendingRestore = nil
                replace(with: item.incoming)
            }
        }
        .task { await membership.start() }
        .onChange(of: backupReminderIntervalDays) { _, _ in
            guard isBackupReminderEnabled else { return }
            Task {
                let schedulingSucceeded = await scheduleBackupReminder()
                isBackupReminderEnabled = BackupReminderPreferencePolicy.enabledValue(
                    requestedEnabled: true,
                    schedulingSucceeded: schedulingSucceeded
                )
            }
        }
        .membershipPaywall(context: $membershipPaywallContext)
    }

    // MARK: - Create Backup

    private var createBackupSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("backup.create"))
                .numiSectionHeading()

            // Info row
            HStack(spacing: NumiSpacing.s3) {
                NumiSymbol(systemName: "lock.doc", size: 25)
                    .numiIconTile()

                VStack(alignment: .leading, spacing: 2) {
                    Text(NumiLocalized.string("backup.encrypted"))
                        .font(NumiFont.rounded(size: 17, weight: .medium))
                        .foregroundStyle(NumiColor.textPrimary)
                    Text(NumiLocalized.string("backup.encrypted.desc"))
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.textTertiary)
                }
            }
            .padding(.horizontal, NumiSpacing.s4)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .numiCard()

            // Password input card
            HStack(spacing: NumiSpacing.s3) {
                Text(NumiLocalized.string("backup.password"))
                    .font(NumiFont.body)
                    .foregroundStyle(NumiColor.textPrimary)

                Spacer()

                SecureField(NumiLocalized.string("backup.set.password"), text: $backupPassword)
                    .textFieldStyle(NumiTextFieldStyle())
                    .font(NumiFont.body)
                    .multilineTextAlignment(.trailing)
            }
            .padding(.horizontal, NumiSpacing.s4)
            .frame(minHeight: 60)
            .frame(maxWidth: .infinity, alignment: .leading)
            .numiCard()

            // Create button
            Button {
                startCreatingBackup()
            } label: {
                Text(NumiLocalized.string("backup.create"))
            }
            .buttonStyle(NumiActionStyle(icon: "sticker19"))
            .disabled(backupPassword.isEmpty)
        }
    }

    private var backupReminderSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("backup.reminder.title"))
                .numiSectionHeading()

            VStack(spacing: 0) {
                HStack(spacing: NumiSpacing.s3) {
                    NumiSymbol(systemName: "bell.badge", size: 25)
                        .numiIconTile()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(NumiLocalized.string("backup.reminder.enable"))
                            .font(NumiFont.rounded(size: 17, weight: .medium))
                            .foregroundStyle(NumiColor.textPrimary)
                        Text(NumiLocalized.string("backup.reminder.desc"))
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Toggle(NumiLocalized.string("backup.reminder.enable"), isOn: Binding(
                        get: { isBackupReminderEnabled },
                        set: { configureBackupReminder($0) }
                    ))
                    .toggleStyle(NumiSwitchStyle(showsLabel: false))
                    .accessibilityIdentifier("toggle.backup.reminder.enable")
                }
                .padding(.horizontal, NumiSpacing.s4)
                .padding(.vertical, 14)

                if isBackupReminderEnabled {
                    NumiInsetDivider(leadingInset: 48)
                    Picker(NumiLocalized.string("backup.reminder.interval"), selection: $backupReminderIntervalDays) {
                        Text(NumiLocalized.string("backup.reminder.interval.7")).tag(7)
                        Text(NumiLocalized.string("backup.reminder.interval.14")).tag(14)
                        Text(NumiLocalized.string("backup.reminder.interval.30")).tag(30)
                    }
                    .font(NumiFont.body)
                    .padding(.horizontal, NumiSpacing.s4)
                    .padding(.vertical, 8)
                }
            }
            .numiCard()
        }
        .accessibilityIdentifier("backup.reminder")
    }

    // MARK: - Restore Backup

    private var restoreBackupSection: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            Text(NumiLocalized.string("backup.restore"))
                .numiSectionHeading()

            HStack(spacing: NumiSpacing.s3) {
                Text(NumiLocalized.string("backup.password"))
                    .font(NumiFont.body)
                    .foregroundStyle(NumiColor.textPrimary)

                Spacer()

                SecureField(NumiLocalized.string("backup.password"), text: $restorePassword)
                    .textFieldStyle(NumiTextFieldStyle())
                    .font(NumiFont.body)
                    .multilineTextAlignment(.trailing)
                    .onChange(of: restorePassword) { _, _ in pendingRestore = nil }
                    .accessibilityIdentifier("backup.restore.password")
            }
            .padding(.horizontal, NumiSpacing.s4)
            .frame(minHeight: 60)
            .frame(maxWidth: .infinity, alignment: .leading)
            .numiCard()

            Button {
                showRestoreFile = true
            } label: {
                HStack(spacing: NumiSpacing.s3) {
                    NumiSymbol(systemName: "square.and.arrow.down", size: 25)
                        .numiIconTile()

                    VStack(alignment: .leading, spacing: 2) {
                        Text(NumiLocalized.string("backup.restore.from"))
                            .font(NumiFont.rounded(size: 17, weight: .medium))
                            .foregroundStyle(NumiColor.textPrimary)
                        Text(NumiLocalized.string("backup.restore.file.hint"))
                            .font(NumiFont.footnote)
                            .foregroundStyle(NumiColor.textTertiary)
                    }

                    Spacer()

                    NumiSymbol(systemName: "chevron.right", size: 15)
                        .foregroundStyle(NumiColor.textTertiary)
                }
                .padding(.horizontal, NumiSpacing.s4)
                .padding(.vertical, 14)
                .numiCard()
            }
            .buttonStyle(NumiPressStyle())
            .disabled(restorePassword.isEmpty)
            .accessibilityIdentifier("backup.restore.selectFile")
            .fileImporter(
                isPresented: $showRestoreFile,
                allowedContentTypes: [.data]
            ) { result in
                handleRestore(result)
            }

            Text(NumiLocalized.string("nm.restore.info")).font(NumiFont.footnote)
            if undoAvailable {
                Button(NumiLocalized.string("nm.undo")) {
                    handleRestore(.success(BackupService.recoveryURL))
                }.disabled(restorePassword.isEmpty)
                Button(NumiLocalized.string("nm.erase"), role: .destructive) { confirmErase = true }
                    .numiPrompt(NumiLocalized.string("nm.erase"), isPresented: $confirmErase,
                                confirm: NumiLocalized.string("common.delete"), destructive: true, action: {
                        do {
                            try FileManager.default.removeItem(at: BackupService.recoveryURL)
                            undoAvailable = false
                            pendingRestore = nil
                        } catch { toast = NumiToastMessage(localizedImportErrorDetail(error), isError: true) }
                    })
            }
            Text(NumiLocalized.string("backup.restore.warning"))
                .font(NumiFont.footnote)
                .foregroundStyle(NumiColor.negativeText)
        }
    }

    // MARK: - Actions

    private func startCreatingBackup() {
        switch membership.decision(for: .openEncryptedBackup) {
        case .granted:
            createBackup()
        case .blocked(let context):
            membershipPaywallContext = context
        }
    }

    private func createBackup() {
        let snapshot: BookkeepingSnapshot
        do { snapshot = try LedgerBackup().capture(exportSnapshot()) }
        catch {
            toast = NumiToastMessage(localizedImportErrorDetail(error), isError: true)
            return
        }
        let result = BackupService.shared.createBackup(snapshot: snapshot, password: backupPassword)
        switch result {
        case .success(let url):
            lastBackupTimestamp = Date().timeIntervalSince1970
            if isBackupReminderEnabled {
                Task {
                    let schedulingSucceeded = await scheduleBackupReminder()
                    isBackupReminderEnabled = BackupReminderPreferencePolicy.enabledValue(
                        requestedEnabled: true,
                        schedulingSucceeded: schedulingSucceeded
                    )
                }
            }
            shareURL = ShareableURL(url: url)
            // 延迟显示 toast，避免与分享面板冲突
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                toast = NumiToastMessage(NumiLocalized.string( "backup.success"))
            }
        case .failure(let error):
            toast = NumiToastMessage(error.displayMessage, isError: true)
        }
    }

    private func configureBackupReminder(_ isEnabled: Bool) {
        guard isEnabled else {
            isBackupReminderEnabled = false
            BackupReminderScheduler.cancel()
            return
        }
        switch membership.decision(for: .openEncryptedBackup) {
        case .granted:
            Task {
                guard await BackupReminderScheduler.requestAuthorization() else {
                    toast = NumiToastMessage(NumiLocalized.string("backup.reminder.authorization.failed"), isError: true)
                    return
                }
                let schedulingSucceeded = await scheduleBackupReminder()
                isBackupReminderEnabled = BackupReminderPreferencePolicy.enabledValue(
                    requestedEnabled: true,
                    schedulingSucceeded: schedulingSucceeded
                )
            }
        case .blocked(let context):
            membershipPaywallContext = context
        }
    }

    private func scheduleBackupReminder() async -> Bool {
        let lastBackupAt = lastBackupTimestamp > 0 ? Date(timeIntervalSince1970: lastBackupTimestamp) : nil
        let schedulingSucceeded = await BackupReminderScheduler.schedule(
            lastBackupAt: lastBackupAt,
            intervalDays: backupReminderIntervalDays
        )
        guard schedulingSucceeded else {
            toast = NumiToastMessage(NumiLocalized.string("backup.reminder.schedule.failed"), isError: true)
            return false
        }
        return true
    }

    private func replace(with snapshot: BookkeepingSnapshot) {
        do {
            try snapshot.validateForRestore()
            let backup = LedgerBackup()
            let current = try backup.capture(exportSnapshot())
            try BackupService.shared.protect(current, password: pendingPassword)
            undoAvailable = true
            try backup.restore(snapshot, writeLedger: importSnapshot)
            pendingRestore = nil
            restorePassword = ""
            toast = NumiToastMessage(NumiLocalized.string("backup.restore.success", snapshot.transactions.count))
        } catch { toast = NumiToastMessage(localizedImportErrorDetail(error), isError: true) }
    }

    private func handleRestore(_ result: Result<URL, Error>, password: String? = nil) {
        switch result {
        case .success(let url):
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }

            pendingRestore = nil
            let original = password ?? restorePassword
            switch BackupService.shared.restoreBackup(from: url, password: original) {
            case .success(let snapshot):
                do {
                    let review = try RestoreReview(source: .encrypted, incoming: snapshot,
                                                   current: LedgerBackup().capture(exportSnapshot()))
                    pendingPassword = original
                    pendingRestore = review
                } catch {
                    toast = NumiToastMessage(localizedImportErrorDetail(error), isError: true)
                }
            case .failure(let error):
                toast = NumiToastMessage(error.displayMessage, isError: true)
            }
        case .failure(let error):
            toast = NumiToastMessage(NumiLocalized.string("io.import.file.fail", error.localizedDescription), isError: true)
        }
    }

}
