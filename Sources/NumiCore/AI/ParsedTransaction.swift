import Foundation

// MARK: - AI 解析结果

public struct ParsedTransaction: Codable, Equatable, Sendable {
    public let type: TransactionType
    public let amount: Decimal
    public let currencyCode: String?
    public let categoryName: String
    public let accountName: String?
    public let targetAccountName: String?
    public let occurredAt: Date
    public let note: String

    public init(
        type: TransactionType,
        amount: Decimal,
        categoryName: String,
        currencyCode: String? = nil,
        accountName: String? = nil,
        targetAccountName: String? = nil,
        occurredAt: Date = Date(),
        note: String = ""
    ) {
        self.type = type
        self.amount = amount
        self.currencyCode = currencyCode?.uppercased()
        self.categoryName = categoryName
        self.accountName = accountName
        self.targetAccountName = targetAccountName
        self.occurredAt = occurredAt
        self.note = note
    }
}

// MARK: - LLM 返回的原始 DTO

struct ParsedTransactionDTO: Decodable {
    let type: TransactionType
    let currency: String?
    let amount: Decimal
    let category: String?
    let account: String?
    let targetAccount: String?
    let date: String?
    let note: String?
}
