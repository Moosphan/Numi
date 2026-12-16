import XCTest
import NumiCore
@testable import NumiAppUI

final class StatementSelectionTests: XCTestCase {
    private func preview(_ text: String, existing: [NumiCore.Transaction] = []) throws -> CSVImportResult {
        let doc = try CSVImportDocument(csv: text)
        return NumiCSVImporter.preview(document: doc, mapping: CSVImportMapping(headers: doc.headers),
            context: CSVImportContext(ledger: Ledger(name: "Daily", currencyCode: "CNY"), categories: [], accounts: []),
            existing: existing)
    }

    func testOnlyExplicitlySelectedSimilarRowsCanBeImported() throws {
        let id = UUID()
        let result = try preview("""
        id,type,amount,date,note
        \(id),expense,2,2026-01-02,Cafe
        \(id),expense,2,2026-01-02,Cafe
        \(id),expense,3,2026-01-02,Cafe
        ,expense,2,2026-01-02,Cafe
        ,expense,?,2026-01-02,Cafe
        ,expense,5,2026-01-02,"First
        Second"
        ,income,8,2026-01-02,Refund
        """)
        XCTAssertEqual(result.candidates.map(\.line), [2, 5, 7, 9])
        XCTAssertEqual(result.matches.map(\.kind), [.duplicate, .conflict, .similar])
        var selection = StatementSelection()
        XCTAssertEqual(selection.summary(for: result.candidates).transactions, result.transactions)
        selection.clear()
        XCTAssertTrue(selection.summary(for: result.candidates).transactions.isEmpty)
        selection.toggle(result.candidates[1])
        let selected = selection.summary(for: result.candidates)
        XCTAssertEqual(selected.transactions, [result.matches[2].transaction])
        XCTAssertEqual(selected.totals.map(\.amount.minorUnits), [200])
        selection.reset()
        XCTAssertFalse(selection.includes(result.candidates[1]))
        XCTAssertEqual(selection.summary(for: result.candidates).transactions, result.transactions)
    }

    func testSelectionPastTwentyUsesSourceLinesAcrossPreviews() throws {
        let fields = "type,amount,note\n"
        let rows = (1...26).map { "expense,\($0),Item \($0)" }.joined(separator: "\n")
        let result = try preview(fields + rows)
        var selection = StatementSelection()
        selection.toggle(result.candidates[20])
        let revised = try preview(fields + rows)
        let chosen = selection.summary(for: revised.candidates)
        XCTAssertEqual(chosen.transactions.count, 25)
        XCTAssertFalse(chosen.transactions.contains { $0.note == "Item 21" })
        XCTAssertEqual(chosen.totals.first?.amount.minorUnits, 33000)
        XCTAssertEqual(chosen.transactions.last?.id, revised.transactions.last?.id)
    }

    func testNeverMergeDirectionsOrCurrenciesAndRecoverFromOverflow() throws {
        let result = try preview("""
        type,amount,currency
        expense,3,USD
        income,2,USD
        expense,4,CNY
        expense,5,USD
        expense,92233720368547758.07,CNY
        """)
        var selection = StatementSelection()
        XCTAssertTrue(selection.summary(for: result.candidates).overflow)
        selection.toggle(result.candidates[4])
        let summary = selection.summary(for: result.candidates)
        XCTAssertFalse(summary.overflow)
        XCTAssertEqual(summary.totals.map(\.amount.currencyCode), ["CNY", "USD", "USD"])
        XCTAssertEqual(summary.totals.map(\.type), [.expense, .expense, .income])
        XCTAssertEqual(summary.totals.map(\.amount.minorUnits), [400, 800, 200])
    }

    func testWalletSkipsAreNeverSelectable() throws {
        let text = """
        报表
        交易时间,交易对方,交易类型,收/支,金额(元),当前状态,交易单号
        2026-01-03 12:11:00,Cafe,消费,支出,8,支付成功,A123
        2026-01-03 12:11:00,Shop,退款,收入,8,已退款,A124
        2026-01-03 12:11:00,Cafe,消费,支出,8,支付成功,A123
        """
        let result = try preview(text)
        XCTAssertEqual(result.candidates.map(\.line), [3])
        XCTAssertEqual(result.errors.map(\.lineNumber), [4])
        XCTAssertEqual(result.matches.map(\.line), [5])
        XCTAssertTrue(try preview(text, existing: result.transactions).candidates.isEmpty)
    }

    func testSkippedReasonsAndSelectionLabelsInAllFourLanguages() {
        NumiAppUILocalization.registerBundle()
        for code in ["zh-Hans", "zh-Hant", "en", "ja"] {
            let locale = Locale(identifier: code)
            for key in ["statement.source.alipay", "statement.source.wechat"] {
                XCTAssertNotEqual(NumiLocalized.lookup(key, locale: locale), key)
            }
            for key in ["statement.source.one", "statement.source.rows"] {
                XCTAssertTrue(NumiLocalized.format(key, arguments: [17], locale: locale).contains("17"))
            }
            for column in WalletColumn.allCases {
                let key = "statement.column." + column.rawValue
                let name = NumiLocalized.lookup(key, locale: locale)
                XCTAssertNotEqual(name, key)
                for reason in ["duplicate", "missing"] {
                    let text = NumiLocalized.format("statement.file." + reason, arguments: [name], locale: locale)
                    XCTAssertTrue(text.contains(name))
                }
            }
            for suffix in ["title", "original", "multiple", "split", "quote", "quoteHelp", "header", "headerHelp", "sheets", "retry",
                           "empty", "emptyHelp", "encoding", "encodingHelp", "unreadable", "download", "format", "formatHelp", "limit", "workbook"] {
                let key = "statement.file." + suffix
                XCTAssertNotEqual(NumiLocalized.lookup(key, locale: locale), key)
            }
            XCTAssertTrue(NumiLocalized.format("statement.columns.review", arguments: [12], locale: locale).contains("12"))
            for filter in StatementPreview.SkipFilter.allCases {
                let key = "statement.filter." + filter.rawValue
                XCTAssertNotEqual(NumiLocalized.lookup(key, locale: locale), key)
            }
            XCTAssertTrue(NumiLocalized.format("statement.compare", arguments: [27], locale: locale).contains("#27"))
            XCTAssertTrue(NumiLocalized.format("statement.conflict.review", arguments: [27], locale: locale).contains("27"))
            XCTAssertNotEqual(NumiLocalized.lookup("statement.conflict.help", locale: locale), "statement.conflict.help")
            for reason in WalletReviewReason.allCases {
                let key = "statement.skip." + reason.rawValue
                XCTAssertNotEqual(NumiLocalized.lookup(key, locale: locale), key)
            }
            for field in ["title", "account", "choose", "unassigned", "reset", "none", "empty", "overflow", "similar", "invalid"] {
                let key = "statement." + field
                XCTAssertNotEqual(NumiLocalized.lookup(key, locale: locale), key)
            }
            for field in ["import", "selected", "available", "skipped"] {
                let label = NumiLocalized.format("statement." + field, arguments: [37], locale: locale)
                XCTAssertTrue(label.contains("37"))
            }
        }
    }

    func testFileProblemUsesSourceLineAndSafeMessages() throws {
        NumiAppUILocalization.registerBundle()
        let errors: [Error] = [WalletHeaderError.missing(line: 3, column: .order),
                               WalletHeaderError.duplicate(line: 4, column: .amount),
                               WalletHeaderError.multiple(line: 7),
                               CSVImportDocumentError.malformedQuotedField(line: 12),
                               CSVImportDocumentError.unterminatedQuotedField(line: 13),
                               CSVImportDocumentError.missingHeader, CSVImportDocumentError.duplicateHeader,
                               WalletWorkbookError.ambiguous]
        let problems = try errors.map { try XCTUnwrap(StatementFileProblem($0)) }
        XCTAssertEqual(problems.map(\.line), [3, 4, 7, 12, 13, nil, nil, nil])
        for problem in problems {
            XCTAssertFalse(problem.reason.isEmpty || problem.reason.contains("statement."))
            XCTAssertFalse(problem.advice.isEmpty || problem.advice.contains("statement."))
        }
        let fileErrors: [Error] = [StatementFileError.empty, StatementFileError.encoding, StatementFileError.unreadable,
                                   StatementFileError.unsupportedFormat, WalletWorkbookError.tooLarge,
                                   WalletWorkbookError.damaged, WalletWorkbookError.unsupported]
        for error in fileErrors {
            let problem = try XCTUnwrap(StatementFileProblem(error))
            XCTAssertNil(problem.line)
            XCTAssertFalse(problem.reason.hasPrefix("statement."))
            XCTAssertFalse(problem.advice.hasPrefix("statement.") || problem.advice.hasPrefix("nm."))
        }
    }

    func testSourceCountsIncludeSkippedRowsWithoutLeakingInput() throws {
        NumiAppUILocalization.registerBundle()
        let doc = try CSVImportDocument(csv: """
        交易时间,交易对方,收/支,金额,交易状态,交易单号
        2026-01-01 10:01:00,Private,支出,87.60,支付成功,A100123
        2026-01-01 10:01:00,Private,支出,87.60,支付成功,A100123
        2026-01-01 10:01:00,Private,支出,87.60,已退款,A100124
        """)
        let input = StatementPreview.Input(mapping: CSVImportMapping(headers: doc.headers), accounts: [:], rules: [:])
        let context = CSVImportContext(ledger: Ledger(name: "Test", currencyCode: "CNY"), categories: [], accounts: [])
        let preview = StatementPreview(input: input, document: doc, context: context, existing: [])
        let expected = [NumiLocalized.string("statement.source.wechat"), "CSV",
                        NumiLocalized.string("statement.source.rows", 3)].joined(separator: " · ")
        XCTAssertEqual(preview.sourceLabel, expected)
        XCTAssertEqual(preview.candidates.count, 1)
        XCTAssertEqual(preview.skipped.count, 2)
    }

    func testPreviewPartitionsEveryLineAndHidesSkippedAmounts() throws {
        NumiAppUILocalization.registerBundle()
        let doc = try CSVImportDocument(csv: """
        交易时间,交易对方,交易分类,收/支,金额,交易状态,交易订单号
        2026-12-01 12:00:00,Cafe,消费,支出,13.50,交易成功,A10001
        2026-12-01 12:00:00,Cafe,消费,支出,13.50,已退款￥13.50,A10002
        2026-12-01 12:00:00,Cafe,消费,支出,13.50,交易成功,A10001
        2026-12-01 12:00:00,Cafe,消费,支出,15.50,交易成功,A10001
        2026-12-01 12:00:00,Shop,消费,支出,15.50,交易成功,A10003
        2026-12-01 12:00:00,Cafe,消费,支出,13.50,交易成功,A10004
        2026-12-01 12:00:00,Cafe,消费,支出,13.50,交易成功,A10004
        """)
        let input = StatementPreview.Input(mapping: CSVImportMapping(headers: doc.headers), accounts: [:], rules: ["Shop": UUID()])
        let context = CSVImportContext(ledger: Ledger(name: "Test", currencyCode: "CNY"), categories: [], accounts: [])
        let preview = StatementPreview(input: input, document: doc, context: context, existing: [])
        XCTAssertEqual(preview.candidates.map(\.line), [7])
        XCTAssertEqual(preview.skipped.map(\.line), [2, 3, 4, 5, 6, 8])
        XCTAssertEqual(preview.merchants, ["Cafe", "Shop"])
        XCTAssertEqual(preview.filters, [.all, .conflict, .duplicate, .refund, .other])
        XCTAssertEqual(preview.rows(for: .all).map(\.line), preview.skipped.map(\.line))
        XCTAssertEqual(preview.rows(for: .conflict).map(\.line), [2, 4, 5])
        XCTAssertEqual(preview.rows(for: .duplicate).map(\.line), [8])
        XCTAssertEqual(preview.rows(for: .refund).map(\.line), [3])
        XCTAssertEqual(preview.rows(for: .other).map(\.line), [6])
        XCTAssertTrue(preview.rows(for: .transfer).isEmpty)
        XCTAssertTrue(preview.skipped[0].message(privacy: .init(isHidden: true)).contains("#5"))
        for row in preview.skipped {
            let text = row.message(privacy: PrivacyAmountDisplayPolicy(isHidden: true))
            XCTAssertFalse(text.contains("13.50") || text.contains("15.50") || text.contains("A100"))
        }
    }

    func testConflictsWithExistingEntriesAndTransfersHaveDistinctFilters() throws {
        let context = CSVImportContext(ledger: Ledger(name: "Test", currencyCode: "CNY"), categories: [], accounts: [])
        let text = """
        交易时间,交易对方,交易分类,收/支,金额,交易状态,交易订单号
        2026-12-01 12:00:00,Cafe,消费,支出,13.50,交易成功,A10001
        2026-12-01 12:00:00,Bank,转账,支出,3,交易成功,A10002
        """
        let doc = try CSVImportDocument(csv: text)
        let input = StatementPreview.Input(mapping: CSVImportMapping(headers: doc.headers), accounts: [:], rules: [:])
        let first = StatementPreview(input: input, document: doc, context: context, existing: [])
        XCTAssertEqual(first.filters, [.all, .transfer])
        let updated = try CSVImportDocument(csv: text.replacingOccurrences(of: "13.50", with: "14.00"))
        let result = StatementPreview(input: input, document: updated, context: context, existing: first.candidates.map(\.transaction))
        XCTAssertTrue(result.candidates.isEmpty)
        XCTAssertEqual(result.rows(for: .conflict).map(\.line), [2])
        XCTAssertEqual(result.rows(for: .transfer).map(\.line), [3])
        let message = result.skipped[0].message(privacy: .init(isHidden: true))
        XCTAssertFalse(message.contains("#") || message.contains("14.00") || message.contains("A10001"))
    }

    func testOnlyFillMissingAccountsInTheirOwnCurrencyAndNeverForTransfers() throws {
        let bank = Account(name: "Bank", type: .cash, balance: .zero(currencyCode: "CNY"))
        let local = Account(name: "Notes", type: .cash, balance: .zero(currencyCode: "CNY"))
        let dollar = Account(name: "USD", type: .cash, balance: .zero(currencyCode: "USD"))
        let hidden = Account(name: "Old", type: .cash, balance: .zero(currencyCode: "USD"), isHidden: true)
        let context = CSVImportContext(ledger: Ledger(name: "Test", currencyCode: "CNY"), categories: [],
                                       accounts: [bank, local, dollar, hidden])
        let doc = try CSVImportDocument(csv: """
        type,amount,currency,account,targetAccount
        income,9.50,CNY,Bank,
        expense,12,CNY,,
        expense,7,USD,,
        transfer,7,CNY,,Bank
        transfer,7,CNY,Bank,Notes
        expense,20,CNY,Unknown,
        """)
        func prepare(_ accounts: [String: UUID]) -> StatementPreview {
            let input = StatementPreview.Input(mapping: CSVImportMapping(headers: doc.headers), accounts: accounts, rules: [:])
            return StatementPreview(input: input, document: doc, context: context, existing: [])
        }
        var selection = StatementSelection()
        let first = prepare([:])
        XCTAssertEqual(first.accountCurrencies, ["CNY", "USD"])
        XCTAssertEqual(first.skipped.map(\.line), [5, 7])
        XCTAssertFalse(selection.summary(for: first.candidates).canImport)
        for invalid in [local.id, hidden.id, UUID()] {
            let partial = prepare(["CNY": local.id, "USD": invalid])
            XCTAssertFalse(selection.summary(for: partial.candidates).canImport)
        }
        let partial = prepare(["CNY": local.id])
        selection.toggle(partial.candidates[2])
        XCTAssertTrue(selection.summary(for: partial.candidates).canImport)
        let ready = prepare(["CNY": local.id, "USD": dollar.id])
        XCTAssertEqual(ready.candidates.map(\.transaction.accountID), [bank.id, local.id, dollar.id, bank.id])
        XCTAssertEqual(ready.candidates.last?.transaction.targetAccountID, local.id)
        XCTAssertEqual(selection.summary(for: ready.candidates).transactions.count, 3)
        selection.reset()
        XCTAssertTrue(selection.summary(for: ready.candidates).canImport)
        XCTAssertEqual(selection.summary(for: ready.candidates).totals.last?.amount.currencyCode, "USD")
        XCTAssertEqual(ready.skipped.map(\.line), [5, 7])
    }

    func testAssigningAnAccountRechecksExistingRecordsBeforeEnablingImport() throws {
        let cash = Account(name: "Cash", type: .cash, balance: .zero(currencyCode: "CNY"))
        let context = CSVImportContext(ledger: Ledger(name: "Daily", currencyCode: "CNY"), categories: [], accounts: [cash])
        let doc = try CSVImportDocument(csv: "type,amount,date,note\nexpense,8,2026-01-01,Cafe")
        let mapping = CSVImportMapping(headers: doc.headers)
        let existing = NumiCSVImporter.preview(document: doc, mapping: mapping, context: context,
                                               fallbackAccounts: ["CNY": cash.id]).transactions
        let input = StatementPreview.Input(mapping: mapping, accounts: ["CNY": cash.id], rules: [:])
        let preview = StatementPreview(input: input, document: doc, context: context, existing: existing)
        XCTAssertEqual(preview.candidates.first?.similar, true)
        XCTAssertFalse(StatementSelection().summary(for: preview.candidates).canImport)
        let before = NumiCSVImporter.preview(document: doc, mapping: mapping, context: context, existing: existing)
        let ordinary = try XCTUnwrap(before.candidates.first)
        XCTAssertFalse(ordinary.similar)
        var selection = StatementSelection()
        selection.clear()
        selection.toggle(ordinary)
        XCTAssertFalse(selection.summary(for: preview.candidates).canImport)
        selection.toggle(try XCTUnwrap(preview.candidates.first))
        XCTAssertTrue(selection.summary(for: preview.candidates).canImport)
    }
}
