import Foundation

public enum TransactionType: String, Codable, Sendable {
    case expense
    case income
    case transfer
}

public struct Transaction: Codable, Equatable, Identifiable, Sendable {
    public var tags: [String]?
    public var proofCount: Int?
    public var loanID: UUID?
    public var loanDue: Date?
    public var loanReminder: Bool?
    /// Parts of a single payment are deleted and restored together.
    public var splitID: UUID?
    /// Hashed wallet identifiers allow the two sides of a transfer to be reconciled independently.
    public var walletDebit: UUID?
    public var walletCredit: UUID?
    public var matchedPlan: UUID?
    /// The scheduled occurrence is independent of the editable transaction date.
    public var planDueDate: Date?
    public var pendingRefund: Bool?
    public var refundCategoryID: UUID?
    public let id: UUID
    public let type: TransactionType
    public let amount: Money
    public let occurredAt: Date
    public let categoryID: UUID?
    public let accountID: UUID?
    public let targetAccountID: UUID?
    public let ledgerID: UUID
    public let note: String
    public let reimbursementID: UUID?
    public let refundOfTransactionID: UUID?
    /// A converted amount captured when the record was created. It keeps the ledger's
    /// historical totals stable even if shared rate history is later corrected.
    public let convertedAmountAtRecord: Money?

    private enum CodingKeys: String, CodingKey {
        case tags, proofCount
        case loanID, loanDue, loanReminder, splitID, walletDebit, walletCredit, pendingRefund, refundCategoryID, planDueDate, matchedPlan, id, type, amount, occurredAt, categoryID, accountID, targetAccountID, ledgerID, note
        case reimbursementID, refundOfTransactionID, convertedAmountAtRecord
    }

    public init(
        id: UUID = UUID(),
        type: TransactionType,
        amount: Money,
        occurredAt: Date = Date(),
        categoryID: UUID? = nil,
        accountID: UUID? = nil,
        targetAccountID: UUID? = nil,
        ledgerID: UUID = UUID(),
        note: String = "",
        reimbursementID: UUID? = nil,
        refundOfTransactionID: UUID? = nil,
        convertedAmountAtRecord: Money?
    ) {
        self.id = id
        self.type = type
        self.amount = amount
        self.occurredAt = occurredAt
        self.categoryID = categoryID
        self.accountID = accountID
        self.targetAccountID = targetAccountID
        self.ledgerID = ledgerID
        self.note = note
        self.reimbursementID = reimbursementID
        self.refundOfTransactionID = refundOfTransactionID
        self.convertedAmountAtRecord = convertedAmountAtRecord
    }

    public init(
        id: UUID = UUID(),
        type: TransactionType,
        amount: Money,
        occurredAt: Date = Date(),
        categoryID: UUID? = nil,
        accountID: UUID? = nil,
        targetAccountID: UUID? = nil,
        ledgerID: UUID = UUID(),
        note: String = "",
        reimbursementID: UUID? = nil,
        refundOfTransactionID: UUID? = nil
    ) {
        self.init(
            id: id,
            type: type,
            amount: amount,
            occurredAt: occurredAt,
            categoryID: categoryID,
            accountID: accountID,
            targetAccountID: targetAccountID,
            ledgerID: ledgerID,
            note: note,
            reimbursementID: reimbursementID,
            refundOfTransactionID: refundOfTransactionID,
            convertedAmountAtRecord: nil
        )
    }

    public init(
        id: UUID = UUID(),
        type: TransactionType,
        amount: Money,
        occurredAt: Date = Date(),
        categoryID: UUID?,
        accountID: UUID?,
        targetAccountID: UUID?,
        ledgerID: UUID,
        note: String
    ) {
        self.init(
            id: id,
            type: type,
            amount: amount,
            occurredAt: occurredAt,
            categoryID: categoryID,
            accountID: accountID,
            targetAccountID: targetAccountID,
            ledgerID: ledgerID,
            note: note,
            reimbursementID: nil,
            refundOfTransactionID: nil
        )
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.type = try container.decode(TransactionType.self, forKey: .type)
        self.amount = try container.decode(Money.self, forKey: .amount)
        self.occurredAt = try container.decode(Date.self, forKey: .occurredAt)
        self.categoryID = try container.decodeIfPresent(UUID.self, forKey: .categoryID)
        self.accountID = try container.decodeIfPresent(UUID.self, forKey: .accountID)
        self.targetAccountID = try container.decodeIfPresent(UUID.self, forKey: .targetAccountID)
        self.ledgerID = try container.decode(UUID.self, forKey: .ledgerID)
        self.note = try container.decodeIfPresent(String.self, forKey: .note) ?? ""
        pendingRefund = try container.decodeIfPresent(Bool.self, forKey: .pendingRefund)
        refundCategoryID = try container.decodeIfPresent(UUID.self, forKey: .refundCategoryID)
        tags = try container.decodeIfPresent([String].self, forKey: .tags)
        proofCount = try container.decodeIfPresent(Int.self, forKey: .proofCount)
        loanID = try container.decodeIfPresent(UUID.self, forKey: .loanID)
        loanDue = try container.decodeIfPresent(Date.self, forKey: .loanDue)
        loanReminder = try container.decodeIfPresent(Bool.self, forKey: .loanReminder)
        splitID = try container.decodeIfPresent(UUID.self, forKey: .splitID)
        walletDebit = try container.decodeIfPresent(UUID.self, forKey: .walletDebit)
        walletCredit = try container.decodeIfPresent(UUID.self, forKey: .walletCredit)
        self.planDueDate = try container.decodeIfPresent(Date.self, forKey: .planDueDate)
        self.matchedPlan = try container.decodeIfPresent(UUID.self, forKey: .matchedPlan)
        self.reimbursementID = try container.decodeIfPresent(UUID.self, forKey: .reimbursementID)
        self.refundOfTransactionID = try container.decodeIfPresent(UUID.self, forKey: .refundOfTransactionID)
        self.convertedAmountAtRecord = try container.decodeIfPresent(Money.self, forKey: .convertedAmountAtRecord)
    }

    public static func sample(
        type: TransactionType,
        amount: Money,
        categoryID: UUID? = nil,
        accountID: UUID? = nil,
        targetAccountID: UUID? = nil,
        ledgerID: UUID = UUID()
    ) -> Transaction {
        Transaction(type: type, amount: amount, categoryID: categoryID, accountID: accountID, targetAccountID: targetAccountID, ledgerID: ledgerID)
    }
}

public struct BatchTransactionCategoryChange: Equatable, Sendable {
    public let transactionID: UUID
    public let previousCategoryID: UUID?

    public init(transactionID: UUID, previousCategoryID: UUID?) {
        self.transactionID = transactionID
        self.previousCategoryID = previousCategoryID
    }
}

public struct TransactionSummary: Equatable, Sendable {
    public let expense: Money
    public let income: Money
    public let balance: Money
    public let recordCount: Int

    public init(expense: Money, income: Money, balance: Money, recordCount: Int) {
        self.expense = expense
        self.income = income
        self.balance = balance
        self.recordCount = recordCount
    }

    public static func monthly(
        transactions: [Transaction],
        currencyCode: String,
        exchangeRateHistory: ExchangeRateHistory? = nil
    ) throws -> TransactionSummary {
        var expense = Money.zero(currencyCode: currencyCode)
        var income = Money.zero(currencyCode: currencyCode)

        for transaction in transactions {
            guard let type = transaction.reportingType else { continue }
            switch type {
            case .expense:
                let amount = try normalizedAmount(
                    transaction,
                    currencyCode: currencyCode,
                    exchangeRateHistory: exchangeRateHistory
                )
                expense = try transaction.isRefundReceipt ? expense.subtracting(amount) : expense.adding(amount)
            case .income:
                let amount = try normalizedAmount(
                    transaction,
                    currencyCode: currencyCode,
                    exchangeRateHistory: exchangeRateHistory
                )
                income = try income.adding(amount)
            case .transfer:
                continue
            }
        }

        return TransactionSummary(
            expense: expense,
            income: income,
            balance: try income.subtracting(expense),
            recordCount: transactions.count
        )
    }

    package static func normalizedAmount(
        _ transaction: Transaction,
        currencyCode: String,
        exchangeRateHistory: ExchangeRateHistory?
    ) throws -> Money {
        let normalizedCurrencyCode = currencyCode.uppercased()
        guard let converted = LedgerConversion(
            transaction, currencyCode: normalizedCurrencyCode, history: exchangeRateHistory
        ).amount else {
            throw TransactionSummaryError.missingExchangeRate(
                sourceCurrencyCode: transaction.amount.currencyCode,
                targetCurrencyCode: normalizedCurrencyCode
            )
        }
        return converted
    }
}

public enum TransactionSummaryError: Error, Equatable {
    case missingExchangeRate(sourceCurrencyCode: String, targetCurrencyCode: String)
}

public struct CategoryDistributionItem: Equatable {
    public let categoryID: UUID
    public let amount: Money
    public let percentage: Double
}

public enum CategoryDistribution {
    public static func expense(
        transactions: [Transaction],
        currencyCode: String,
        exchangeRateHistory: ExchangeRateHistory? = nil
    ) throws -> [CategoryDistributionItem] {
        return try distribution(
            transactions: transactions,
            type: .expense,
            currencyCode: currencyCode,
            exchangeRateHistory: exchangeRateHistory
        )
    }

    public static func income(
        transactions: [Transaction],
        currencyCode: String,
        exchangeRateHistory: ExchangeRateHistory? = nil
    ) throws -> [CategoryDistributionItem] {
        return try distribution(
            transactions: transactions,
            type: .income,
            currencyCode: currencyCode,
            exchangeRateHistory: exchangeRateHistory
        )
    }

    private static func distribution(
        transactions: [Transaction],
        type: TransactionType,
        currencyCode: String,
        exchangeRateHistory: ExchangeRateHistory?
    ) throws -> [CategoryDistributionItem] {
        var totals: [UUID: Money] = [:]

        for transaction in transactions where transaction.reportingType == type {
            guard let categoryID = transaction.reportingCategory else { continue }
            let amount = try TransactionSummary.normalizedAmount(
                transaction, currencyCode: currencyCode, exchangeRateHistory: exchangeRateHistory
            )
            let current = totals[categoryID] ?? .zero(currencyCode: currencyCode)
            totals[categoryID] = try transaction.isRefundReceipt ? current.subtracting(amount) : current.adding(amount)
        }

        totals = totals.filter { $0.value.minorUnits > 0 }
        let totalMinorUnits = totals.values.reduce(0.0) { $0 + Double($1.minorUnits) }
        guard totalMinorUnits > 0 else { return [] }

        return totals
            .map { categoryID, money in
                CategoryDistributionItem(
                    categoryID: categoryID,
                    amount: money,
                    percentage: Double(money.minorUnits) / totalMinorUnits
                )
            }
            .sorted {
                if $0.amount == $1.amount { return $0.categoryID.uuidString < $1.categoryID.uuidString }
                return $0.amount.minorUnits > $1.amount.minorUnits
            }
    }
}
