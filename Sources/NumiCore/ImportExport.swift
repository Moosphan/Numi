import Foundation

public enum NumiJSONExporter {
    public static func exportSnapshot(from snapshot: BookkeepingSnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(snapshot.publicExport)
    }

    public static func importSnapshot(from data: Data) throws -> BookkeepingSnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(BookkeepingSnapshot.self, from: data)
    }
}

/// A snapshot is structurally valid JSON but cannot safely be restored into a ledger.
public enum SnapshotImportValidationError: Error, Equatable, Sendable {
    case convertedAmountCurrencyMismatch
    case duplicateIdentifier
    case invalidBackupPreferences
}

extension BookkeepingSnapshot {
    public func validateForRestore() throws {
        func checkIDs<T: Identifiable>(_ values: [T]) throws {
            var seen = Set<T.ID>()
            for value in values where !seen.insert(value.id).inserted {
                throw SnapshotImportValidationError.duplicateIdentifier
            }
        }
        try checkIDs(ledgers)
        guard ledgers.isEmpty || ledgers.contains(where: { !$0.isArchived }) else {
            throw SnapshotImportValidationError.invalidBackupPreferences
        }
        try checkIDs(accounts)
        guard accounts.allSatisfy({ $0.creditTerms?.valid(for: $0) != false }) else {
            throw SnapshotImportValidationError.invalidBackupPreferences
        }
        try checkIDs(categories)
        try checkIDs(transactions)
        try validateExtras()
        let loanRows = transactions.filter { $0.loanID != nil }
        let accountIDs = Set(accounts.map(\.id)), ledgerIDs = Set(ledgers.map(\.id))
        for group in Dictionary(grouping: loanRows, by: \.loanID).values {
            guard let loan = Settlement.loan(group), ledgerIDs.contains(loan.original.ledgerID),
                  group.allSatisfy({ $0.accountID.map(accountIDs.contains) == true })
            else { throw SnapshotImportValidationError.invalidBackupPreferences }
        }
        let splitRows = transactions.filter { $0.splitID != nil }
        for group in Dictionary(grouping: splitRows, by: \.splitID).values {
            guard let first = group.first, group.count >= 2,
                  group.contains(where: { $0.reimbursementID == nil }),
                  group.allSatisfy({ $0.ledgerID == first.ledgerID && $0.type == .expense &&
                      $0.amount.currencyCode == first.amount.currencyCode && $0.amount.minorUnits > 0 &&
                      ($0.reimbursementID == nil || $0.reimbursementID == $0.id) }),
                  (try? group.reduce(Money.zero(currencyCode: first.amount.currencyCode)) { try $0.adding($1.amount) }) != nil
            else { throw SnapshotImportValidationError.invalidBackupPreferences }
        }
        try checkIDs(budgetSettings)
        guard budgetSettings.allSatisfy({ $0.cycle.valid(for: $0.period) &&
            (!$0.period.isProject || !$0.isRolloverEnabled) }) else {
            throw SnapshotImportValidationError.invalidBackupPreferences
        }
        try checkIDs(subscriptions)
        if let rules = recurringRules {
            try checkIDs(rules)
            let used = Set(subscriptions.map(\.id) + installmentPeriods.map(\.id))
            guard rules.allSatisfy({ $0.valid && !used.contains($0.id) }) else {
                throw SnapshotImportValidationError.invalidBackupPreferences
            }
        }
        try checkIDs(installmentPlans)
        try checkIDs(installmentPeriods)
        let currencies = Dictionary(uniqueKeysWithValues: ledgers.map { ($0.id, $0.currencyCode) })
        if let preferences = backupPreferences {
            if let rules = preferences.merchants {
                try checkIDs(rules)
                for (id, group) in Dictionary(grouping: rules, by: \.ledgerID) {
                    guard currencies[id] != nil, group.allSatisfy(\.valid),
                          MerchantIndex(group, ledger: id).conflict == nil else {
                        throw SnapshotImportValidationError.invalidBackupPreferences
                    }
                }
            }
            try checkIDs(preferences.templates)
            try checkIDs(preferences.goals)
            if let journals = preferences.journals {
                try checkIDs(journals)
                guard journals.allSatisfy({ $0.valid && currencies[$0.id] != nil }) else {
                    throw SnapshotImportValidationError.invalidBackupPreferences
                }
            }
            if let wishes = preferences.wishes {
                try checkIDs(wishes)
                guard wishes.allSatisfy({ $0.valid && currencies[$0.ledgerID] == $0.amount.currencyCode }) else {
                    throw SnapshotImportValidationError.invalidBackupPreferences
                }
            }
            guard preferences.templates.allSatisfy({ currencies[$0.record.ledgerID] != nil }),
                  preferences.goals.allSatisfy({ goal in
                      let target = goal.target
                      return currencies[goal.ledgerID] == target.amount.currencyCode
                          && target.manual.currencyCode == target.amount.currencyCode
                          && target.amount.minorUnits > 0 && target.manual.minorUnits >= 0
                  }) else {
                throw SnapshotImportValidationError.invalidBackupPreferences
            }
        }
        for record in transactions {
            guard let converted = record.convertedAmountAtRecord, let currency = currencies[record.ledgerID] else { continue }
            guard converted.currencyCode.caseInsensitiveCompare(currency) == .orderedSame else {
                throw SnapshotImportValidationError.convertedAmountCurrencyMismatch
            }
        }
    }
}

public enum NumiCSVExporter {
    public static func exportTransactions(_ transactions: [Transaction]) -> String {
        let hasTags = transactions.contains { $0.tags != nil }
        let hasLoans = transactions.contains { $0.loanID != nil }
        let header = "id,type,amount,currency,occurredAt,categoryID,accountID,targetAccountID,note,reimbursementID,refundOfTransactionID,convertedAmountAtRecord,convertedCurrencyAtRecord"
            + (hasLoans ? ",loanID,loanDue" : "") + (hasTags ? ",tags" : "")
        let rows = transactions.map { transaction in
            var fields = [
                transaction.id.uuidString,
                transaction.type.rawValue,
                decimalString(for: transaction.amount),
                transaction.amount.currencyCode,
                ISO8601DateFormatter().string(from: transaction.occurredAt),
                transaction.categoryID?.uuidString ?? "",
                transaction.accountID?.uuidString ?? "",
                transaction.targetAccountID?.uuidString ?? "",
                escape(transaction.note),
                transaction.reimbursementID?.uuidString ?? "",
                transaction.refundOfTransactionID?.uuidString ?? "",
                transaction.convertedAmountAtRecord.map(decimalString(for:)) ?? "",
                transaction.convertedAmountAtRecord?.currencyCode ?? ""
            ]
            if hasLoans {
                fields.append(transaction.loanID?.uuidString ?? "")
                fields.append(transaction.loanDue.map { ISO8601DateFormatter().string(from: $0) } ?? "")
            }
            if hasTags {
                fields.append(escape(transaction.tags?.map { "#" + $0 }.joined(separator: ",") ?? ""))
            }
            return fields.joined(separator: ",")
        }
        return ([header] + rows).joined(separator: "\n")
    }

    private static func decimalString(for money: Money) -> String {
        let scale = Decimal(Money.scale(for: money.currencyCode))
        let decimal = Decimal(money.minorUnits) / scale
        return NSDecimalNumber(decimal: decimal).stringValue
    }

    private static func escape(_ text: String) -> String {
        if text.contains(",") || text.contains("\"") || text.contains("\n") {
            return "\"\(text.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return text
    }
}

public enum CSVImportErrorCode: Equatable, Sendable {
    case invalidField(CSVImportField)
    case walletReview(WalletReviewReason)
    case accountCurrencyMismatch
    case convertedAmountCurrencyMismatch
}

public struct CSVImportError: Equatable, Sendable {
    public let lineNumber: Int
    public let message: String
    public let code: CSVImportErrorCode?
    public let relatedLine: Int?

    public init(lineNumber: Int, message: String, code: CSVImportErrorCode? = nil, relatedLine: Int? = nil) {
        self.lineNumber = lineNumber
        self.message = message
        self.code = code
        self.relatedLine = relatedLine
    }
}

public struct CSVReviewMatch: Equatable, Sendable {
    public enum Kind: Sendable { case duplicate, conflict, similar }
    public let line: Int
    public let transaction: Transaction
    public let kind: Kind
}

private struct CSVFingerprint: Hashable {
    let ledger: UUID
    let direction: String
    let amount: Money
    let source: UUID?
    let destination: UUID?
    let note: String
    private(set) var seconds: Int64
    var undated: Self {
        var key = self
        key.seconds = 0
        return key
    }
    init(_ tx: Transaction) {
        ledger = tx.ledgerID
        direction = tx.type.rawValue
        amount = tx.amount
        source = tx.accountID
        destination = tx.targetAccountID
        note = tx.note.trimmingCharacters(in: .whitespacesAndNewlines)
        seconds = Int64(tx.occurredAt.timeIntervalSince1970)
    }
}

/// Rows a person can choose to import. Hard conflicts and rejected rows are never candidates.
public struct CSVImportCandidate: Equatable, Sendable {
    public let line: Int
    public let transaction: Transaction
    public let similar: Bool

    public init(line: Int, transaction: Transaction, similar: Bool) {
        self.line = line
        self.transaction = transaction
        self.similar = similar
    }
}

public struct CSVImportResult: Equatable, Sendable {
    public fileprivate(set) var accountCurrencies: Set<String> = []
    public fileprivate(set) var candidates: [CSVImportCandidate] = []
    public let transactions: [Transaction]
    public var matches: [CSVReviewMatch] = []
    public let errors: [CSVImportError]

    public init(transactions: [Transaction], errors: [CSVImportError]) {
        self.transactions = transactions
        self.errors = errors
    }

    /// CSV preserves the original amount currency for each transaction, but does not
    /// carry the ledger's historical exchange-rate snapshots.
    public func containsForeignCurrency(comparedTo referenceCurrencyCode: String) -> Bool {
        transactions.contains {
            $0.amount.currencyCode.caseInsensitiveCompare(referenceCurrencyCode) != .orderedSame
        }
    }
}

public enum CSVImportField: String, CaseIterable, Codable, Identifiable, Sendable {
    case ignored
    case id
    case type
    case amount
    case currency
    case date
    case category
    case account
    case targetAccount
    case note
    case tags
    case loanID, loanDue
    case reimbursementID
    case refundOfTransactionID
    case convertedAmountAtRecord
    case convertedCurrencyAtRecord

    public var id: String { rawValue }
}

public struct CSVImportMapping: Codable, Equatable, Sendable {
    private var assignments: [String: CSVImportField]

    public init(headers: [String]) {
        assignments = Dictionary(uniqueKeysWithValues: headers.map { header in
            (header, Self.defaultField(for: header))
        })
    }

    public func field(for header: String) -> CSVImportField {
        assignments[header] ?? .ignored
    }

    public mutating func assign(_ field: CSVImportField, to header: String) {
        guard assignments[header] != nil else { return }
        if field != .ignored {
            for assignedHeader in assignments.keys where assignments[assignedHeader] == field {
                assignments[assignedHeader] = .ignored
            }
        }
        assignments[header] = field
    }

    public func applying(to headers: [String]) -> CSVImportMapping {
        var updated = CSVImportMapping(headers: headers)
        for header in headers {
            guard let field = assignments[header] else { continue }
            updated.assign(field, to: header)
        }
        return updated
    }

    private static func defaultField(for header: String) -> CSVImportField {
        switch header.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "id", "uuid", "标识": return .id
        case "type", "kind", "类型": return .type
        case "amount", "total", "金额": return .amount
        case "currency", "币种": return .currency
        case "occurredat", "date", "day", "日期": return .date
        case "category", "categoryid", "category_name", "分类": return .category
        case "accountid", "account", "wallet", "账户": return .account
        case "targetaccountid", "targetaccount", "destinationaccount", "目标账户": return .targetAccount
        case "note", "memo", "备注": return .note
        case "tags", "标签", "標籤", "タグ": return .tags
        case "loanid": return .loanID
        case "loandue": return .loanDue
        case "reimbursementid", "报销标识": return .reimbursementID
        case "refundoftransactionid", "退款原交易标识": return .refundOfTransactionID
        case "convertedamountatrecord", "convertedamount", "折算金额": return .convertedAmountAtRecord
        case "convertedcurrencyatrecord", "convertedcurrency", "折算币种": return .convertedCurrencyAtRecord
        default: return .ignored
        }
    }
}

public struct CSVImportRow: Equatable, Sendable {
    public let lineNumber: Int
    public let values: [String]

    public init(lineNumber: Int, values: [String]) {
        self.lineNumber = lineNumber
        self.values = values
    }
}

public enum CSVImportDocumentError: Error, Equatable {
    case missingHeader
    case duplicateHeader
    case unterminatedQuotedField(line: Int)
    case malformedQuotedField(line: Int)
}

public struct CSVImportDocument: Equatable, Sendable {
    public let headers: [String]
    public let rows: [CSVImportRow]

    public enum WalletSource: Sendable { case wechat, alipay }
    public enum Format: String, Sendable { case csv = "CSV", xlsx = "XLSX" }

    public let walletSource: WalletSource?
    public let format: Format
    public var wallet: Bool { walletSource != nil }
    public let skipped: [CSVImportError]
    public private(set) var reviewPayments: [WalletReviewPayment] = []

    init(wallet normalized: WalletCSV, format: Format) {
        headers = normalized.headers
        rows = normalized.rows
        walletSource = normalized.source
        self.format = format
        skipped = normalized.skipped
        reviewPayments = normalized.reviewPayments
    }

    public init(csv: String) throws {
        let records = try Self.parseRecords(csv.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}")))
        if let normalized = try WalletCSV(records) {
            self = Self(wallet: normalized, format: .csv)
            return
        }
        walletSource = nil
        format = .csv
        skipped = []
        guard let header = records.first?.values, !header.isEmpty else {
            throw CSVImportDocumentError.missingHeader
        }
        guard Set(header).count == header.count else {
            throw CSVImportDocumentError.duplicateHeader
        }
        headers = header
        rows = records.dropFirst().map { CSVImportRow(lineNumber: $0.lineNumber, values: $0.values) }
    }

    private static func parseRecords(_ csv: String) throws -> [(lineNumber: Int, values: [String])] {
        var records: [(lineNumber: Int, values: [String])] = []
        var fields: [String] = []
        var field = ""
        var recordLine = 1
        var currentLine = 1
        var isQuoted = false
        var closedQuote = false
        var hasRecordContent = false
        var index = csv.startIndex

        func appendRecord() {
            fields.append(field)
            if hasRecordContent || fields.contains(where: { !$0.isEmpty }) {
                records.append((recordLine, fields))
            }
            fields = []
            field = ""
            hasRecordContent = false
        }

        while index < csv.endIndex {
            let character = csv[index]
            if closedQuote {
                if character == " " || character == "\t" {
                    index = csv.index(after: index)
                    continue
                }
                guard character == "," || character == "\n" else {
                    throw CSVImportDocumentError.malformedQuotedField(line: recordLine)
                }
                closedQuote = false
            }
            if character == "\"" {
                let nextIndex = csv.index(after: index)
                if isQuoted, nextIndex < csv.endIndex, csv[nextIndex] == "\"" {
                    field.append("\"")
                    index = csv.index(after: nextIndex)
                    continue
                }
                if isQuoted || field.isEmpty {
                    closedQuote = isQuoted
                    isQuoted.toggle()
                } else {
                    field.append(character)
                }
                hasRecordContent = true
            } else if character == "," && !isQuoted {
                fields.append(field)
                field = ""
                hasRecordContent = true
            } else if character == "\n" && !isQuoted {
                appendRecord()
                currentLine += 1
                recordLine = currentLine
            } else {
                field.append(character)
                hasRecordContent = true
                if character == "\n" {
                    currentLine += 1
                }
            }
            index = csv.index(after: index)
        }

        guard !isQuoted else { throw CSVImportDocumentError.unterminatedQuotedField(line: recordLine) }
        if hasRecordContent || !field.isEmpty || !fields.isEmpty {
            appendRecord()
        }
        return records
    }
}

public struct CSVImportContext: Sendable {
    public let ledger: Ledger
    public let categories: [Category]
    public let accounts: [Account]

    public init(ledger: Ledger, categories: [Category], accounts: [Account]) {
        self.ledger = ledger
        self.categories = categories
        self.accounts = accounts
    }
}

public enum NumiCSVImporter {
    public static func importTransactions(csv: String, currencyCode: String = "CNY") -> CSVImportResult {
        do {
            let document = try CSVImportDocument(csv: csv)
            return preview(
                document: document,
                mapping: CSVImportMapping(headers: document.headers),
                context: CSVImportContext(ledger: Ledger(name: "CSV Import", currencyCode: currencyCode), categories: [], accounts: [])
            )
        } catch {
            return CSVImportResult(
                transactions: [],
                errors: [CSVImportError(lineNumber: 1, message: "\(error)")]
            )
        }
    }

    public static func preview(
        document: CSVImportDocument,
        mapping: CSVImportMapping,
        context: CSVImportContext,
        existing: [Transaction] = [],
        keepLines: Set<Int> = [],
        walletAccount: UUID? = nil,
        merchantRules: [String: UUID] = [:],
        fallbackAccounts: [String: UUID] = [:]
    ) -> CSVImportResult {
        var seen = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for tx in existing {
            if let debit = tx.walletDebit { seen[debit] = tx }
            if let credit = tx.walletCredit { seen[credit] = tx }
        }
        var fingerprints = Set(existing.map(CSVFingerprint.init))
        var undated: Set<CSVFingerprint> = []
        let usesFallbackDates = !document.headers.contains { mapping.field(for: $0) == .date }
        if usesFallbackDates { undated = Set(fingerprints.map(\.undated)) }
        var matches: [CSVReviewMatch] = []
        var transactions: [Transaction] = []
        var errors = document.skipped
        var candidates: [CSVImportCandidate] = []
        var accountCurrencies = Set<String>()
        let iso = ISO8601DateFormatter()
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd"

        for row in document.rows {
            do {
                guard row.values.count == document.headers.count else {
                    throw ImportFailure("Column count does not match header")
                }
                let values = Dictionary(uniqueKeysWithValues: zip(document.headers, row.values))
                let transactionID = try resolvedTransactionID(from: value(for: .id, in: values, mapping: mapping))
                let type = try transactionType(from: value(for: .type, in: values, mapping: mapping))
                let amount = try requiredValue(for: .amount, in: values, mapping: mapping)
                let currency = value(for: .currency, in: values, mapping: mapping) ?? context.ledger.currencyCode
                let money: Money
                do { money = try Money(decimalString: amount, currencyCode: currency) }
                catch { throw ImportFailure(String(describing: error), code: .invalidField(.amount)) }
                let merchant = value(for: .note, in: values, mapping: mapping) ?? ""
                let rule = document.wallet && type == .expense ? merchantRules[merchant] : nil
                if let rule, !context.categories.contains(where: { $0.id == rule && !$0.isHidden && $0.kind == .expense }) {
                    throw ImportFailure(merchant, code: .walletReview(.category))
                }
                let categoryID = type == .transfer ? nil : try rule ?? resolvedCategoryID(
                    from: value(for: .category, in: values, mapping: mapping),
                    type: type,
                    categories: context.categories
                )
                let suppliedAccount = document.wallet ? walletAccount : try resolvedAccountID(
                    from: value(for: .account, in: values, mapping: mapping),
                    accounts: context.accounts
                )
                // A transfer always requires both explicit endpoints. Never remap a supplied account.
                var accountID = suppliedAccount
                if accountID == nil && type != .transfer {
                    accountCurrencies.insert(money.currencyCode)
                    if let fallback = fallbackAccounts[money.currencyCode],
                       context.accounts.contains(where: { $0.id == fallback && !$0.isHidden && $0.balance.currencyCode == money.currencyCode }) {
                        accountID = fallback
                    }
                }
                let targetAccountID = try resolvedAccountID(
                    from: value(for: .targetAccount, in: values, mapping: mapping),
                    accounts: context.accounts
                )
                if type == .transfer {
                    try validateTransferAccounts(sourceAccountID: accountID, targetAccountID: targetAccountID)
                }
                try validateAccountCurrencies(
                    amount: money,
                    accountID: accountID,
                    targetAccountID: targetAccountID,
                    accounts: context.accounts
                )
                let reimbursementID = try resolvedOptionalUUID(
                    from: value(for: .reimbursementID, in: values, mapping: mapping),
                    fieldName: "reimbursementID"
                )
                let refundOfTransactionID = try resolvedOptionalUUID(
                    from: value(for: .refundOfTransactionID, in: values, mapping: mapping),
                    fieldName: "refundOfTransactionID"
                )
                let convertedAmountAtRecord = try resolvedConvertedAmountAtRecord(
                    amount: value(for: .convertedAmountAtRecord, in: values, mapping: mapping),
                    currencyCode: value(for: .convertedCurrencyAtRecord, in: values, mapping: mapping)
                )
                try validateConvertedAmountCurrency(
                    convertedAmountAtRecord,
                    ledgerCurrencyCode: context.ledger.currencyCode
                )
                var transaction = Transaction(
                    id: transactionID,
                    type: type,
                    amount: money,
                    occurredAt: try date(from: value(for: .date, in: values, mapping: mapping), iso: iso, day: day),
                    categoryID: categoryID,
                    accountID: accountID,
                    targetAccountID: targetAccountID,
                    ledgerID: context.ledger.id,
                    note: value(for: .note, in: values, mapping: mapping) ?? "",
                    reimbursementID: reimbursementID,
                    refundOfTransactionID: refundOfTransactionID,
                    convertedAmountAtRecord: convertedAmountAtRecord
                )
                if let raw = value(for: .tags, in: values, mapping: mapping) {
                    let tags = RecordTags.parse(raw)
                    guard RecordTags.valid(tags) else { throw ImportFailure(raw, code: .invalidField(.tags)) }
                    transaction.tags = tags.isEmpty ? nil : tags
                }
                transaction.loanID = try resolvedOptionalUUID(from: value(for: .loanID, in: values, mapping: mapping), fieldName: "loanID")
                if let due = value(for: .loanDue, in: values, mapping: mapping), !due.isEmpty {
                    transaction.loanDue = try date(from: due, iso: iso, day: day)
                }
                let key = CSVFingerprint(transaction)
                if let original = seen[transaction.id] {
                    let linked = original.walletDebit == transactionID || original.walletCredit == transactionID
                    let same = linked ? (original.amount == money && original.ledgerID == context.ledger.id) :
                        CSVFingerprint(original) == key && original.categoryID == categoryID &&
                        original.convertedAmountAtRecord == convertedAmountAtRecord &&
                        (transaction.tags == nil || original.tags == transaction.tags) &&
                        original.loanID == transaction.loanID && original.reimbursementID == reimbursementID && original.refundOfTransactionID == refundOfTransactionID
                    matches.append(.init(line: row.lineNumber, transaction: transaction, kind: same ? .duplicate : .conflict))
                    continue
                }
                let missingDate = value(for: .date, in: values, mapping: mapping) == nil
                if missingDate && undated.isEmpty { undated = Set(fingerprints.map(\.undated)) }
                let similar = missingDate ? undated.contains(key.undated) : fingerprints.contains(key)
                let needsReview = similar && value(for: .id, in: values, mapping: mapping) == nil
                candidates.append(.init(line: row.lineNumber, transaction: transaction, similar: needsReview))
                if needsReview {
                    matches.append(.init(line: row.lineNumber, transaction: transaction, kind: .similar))
                    guard keepLines.contains(row.lineNumber) else { continue }
                }
                seen[transaction.id] = transaction
                fingerprints.insert(key)
                if missingDate || !undated.isEmpty { undated.insert(key.undated) }
                transactions.append(transaction)
            } catch {
                let importFailure = error as? ImportFailure
                errors.append(CSVImportError(
                    lineNumber: row.lineNumber,
                    message: "\(error)",
                    code: importFailure?.code
                ))
            }
        }

        var result = CSVImportResult(transactions: transactions, errors: errors)
        result.accountCurrencies = accountCurrencies
        result.candidates = candidates
        result.matches = matches
        return result
    }

    private static func value(
        for field: CSVImportField,
        in values: [String: String],
        mapping: CSVImportMapping
    ) -> String? {
        guard let header = values.keys.first(where: { mapping.field(for: $0) == field }) else { return nil }
        let value = values[header]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    private static func requiredValue(
        for field: CSVImportField,
        in values: [String: String],
        mapping: CSVImportMapping
    ) throws -> String {
        guard let value = value(for: field, in: values, mapping: mapping) else {
            throw ImportFailure("Missing \(field.rawValue)", code: .invalidField(field))
        }
        return value
    }

    private static func resolvedTransactionID(from value: String?) throws -> UUID {
        guard let value else { return UUID() }
        guard let id = UUID(uuidString: value) else { throw ImportFailure("Invalid id", code: .invalidField(.id)) }
        return id
    }

    private static func resolvedOptionalUUID(from value: String?, fieldName: String) throws -> UUID? {
        guard let value else { return nil }
        guard let id = UUID(uuidString: value) else { throw ImportFailure("Invalid \(fieldName)") }
        return id
    }

    private static func resolvedConvertedAmountAtRecord(amount: String?, currencyCode: String?) throws -> Money? {
        guard let amount else { return nil }
        guard let currencyCode else {
            throw ImportFailure("Missing convertedCurrencyAtRecord", code: .invalidField(.convertedCurrencyAtRecord))
        }
        return try Money(decimalString: amount, currencyCode: currencyCode)
    }

    private static func validateConvertedAmountCurrency(
        _ convertedAmount: Money?,
        ledgerCurrencyCode: String
    ) throws {
        guard let convertedAmount else { return }
        guard convertedAmount.currencyCode.caseInsensitiveCompare(ledgerCurrencyCode) == .orderedSame else {
            throw ImportFailure(
                "Converted amount currency does not match ledger currency",
                code: .convertedAmountCurrencyMismatch
            )
        }
    }

    private static func transactionType(from value: String?) throws -> TransactionType {
        switch value?.lowercased() {
        case "expense", "支出": return .expense
        case "income", "收入": return .income
        case "transfer", "转账": return .transfer
        default: throw ImportFailure("Invalid type", code: .invalidField(.type))
        }
    }

    private static func date(from value: String?, iso: ISO8601DateFormatter, day: DateFormatter) throws -> Date {
        guard let value else { return Date() }
        if let date = iso.date(from: value) { return date }
        guard let date = day.date(from: value) else { throw ImportFailure("Invalid date", code: .invalidField(.date)) }
        return date
    }

    private static func resolvedCategoryID(
        from value: String?,
        type: TransactionType,
        categories: [Category]
    ) throws -> UUID? {
        guard let value else { return nil }
        let category = categories.first { $0.id.uuidString.caseInsensitiveCompare(value) == .orderedSame }
            ?? categories.first { $0.name.caseInsensitiveCompare(value) == .orderedSame && (($0.kind == .expense) == (type == .expense)) }
        guard let category else { throw ImportFailure("Unknown category \(value)", code: .invalidField(.category)) }
        return category.id
    }

    private static func resolvedAccountID(from value: String?, accounts: [Account]) throws -> UUID? {
        guard let value else { return nil }
        let account = accounts.first { $0.id.uuidString.caseInsensitiveCompare(value) == .orderedSame }
            ?? accounts.first { $0.name.caseInsensitiveCompare(value) == .orderedSame }
        guard let account else { throw ImportFailure("Unknown account \(value)", code: .invalidField(.account)) }
        return account.id
    }

    private static func validateTransferAccounts(sourceAccountID: UUID?, targetAccountID: UUID?) throws {
        guard let sourceAccountID, let targetAccountID, sourceAccountID != targetAccountID else {
            throw ImportFailure("Transfer requires distinct source and target accounts")
        }
    }

    private static func validateAccountCurrencies(
        amount: Money,
        accountID: UUID?,
        targetAccountID: UUID?,
        accounts: [Account]
    ) throws {
        let selectedAccountIDs = [accountID, targetAccountID].compactMap { $0 }
        for selectedAccountID in selectedAccountIDs {
            guard let account = accounts.first(where: { $0.id == selectedAccountID }) else { continue }
            guard account.balance.currencyCode.caseInsensitiveCompare(amount.currencyCode) == .orderedSame else {
                throw ImportFailure(
                    "Account currency does not match transaction currency",
                    code: .accountCurrencyMismatch
                )
            }
        }
    }

    private struct ImportFailure: Error, CustomStringConvertible {
        let description: String
        let code: CSVImportErrorCode?

        init(_ description: String, code: CSVImportErrorCode? = nil) {
            self.description = description
            self.code = code
        }
    }
}
