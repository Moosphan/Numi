import SwiftUI
import NumiCore

/// Only carry known labels and a physical line number into the explanation.
struct StatementFileProblem: Identifiable {
    let id = UUID()
    let line: Int?
    let reason: String
    let advice: String

    init?(_ error: Error) {
        switch error {
        case WalletHeaderError.missing(let line, let column):
            self.line = line
            reason = NumiLocalized.string("statement.file.missing", NumiLocalized.string("statement.column." + column.rawValue))
            advice = NumiLocalized.string("statement.file.original")
        case WalletHeaderError.duplicate(let line, let column):
            self.line = line
            reason = NumiLocalized.string("statement.file.duplicate", NumiLocalized.string("statement.column." + column.rawValue))
            advice = NumiLocalized.string("statement.file.original")
        case WalletHeaderError.multiple(let line):
            self.line = line
            reason = NumiLocalized.string("statement.file.multiple")
            advice = NumiLocalized.string("statement.file.split")
        case CSVImportDocumentError.malformedQuotedField(let line),
             CSVImportDocumentError.unterminatedQuotedField(let line):
            self.line = line
            reason = NumiLocalized.string("statement.file.quote")
            advice = NumiLocalized.string("statement.file.quoteHelp")
        case CSVImportDocumentError.missingHeader, CSVImportDocumentError.duplicateHeader:
            line = nil
            reason = NumiLocalized.string("statement.file.header")
            advice = NumiLocalized.string("statement.file.headerHelp")
        case StatementFileError.empty:
            line = nil
            reason = NumiLocalized.string("statement.file.empty")
            advice = NumiLocalized.string("statement.file.emptyHelp")
        case StatementFileError.encoding:
            line = nil
            reason = NumiLocalized.string("statement.file.encoding")
            advice = NumiLocalized.string("statement.file.encodingHelp")
        case StatementFileError.unreadable:
            line = nil
            reason = NumiLocalized.string("statement.file.unreadable")
            advice = NumiLocalized.string("statement.file.download")
        case StatementFileError.unsupportedFormat:
            line = nil
            reason = NumiLocalized.string("statement.file.format")
            advice = NumiLocalized.string("statement.file.formatHelp")
        case WalletWorkbookError.tooLarge:
            line = nil
            reason = NumiLocalized.string("statement.file.limit")
            advice = NumiLocalized.string("nm.xlsx.limit")
        case WalletWorkbookError.unsupported, WalletWorkbookError.damaged:
            line = nil
            reason = NumiLocalized.string("statement.file.workbook")
            advice = NumiLocalized.string("nm.xlsx.failed")
        case WalletWorkbookError.ambiguous:
            line = nil
            reason = NumiLocalized.string("statement.file.sheets")
            advice = NumiLocalized.string("nm.xlsx.multiple")
        default: return nil
        }
    }
}

struct StatementProblemSheet: View {
    let problem: StatementFileProblem
    let close: () -> Void
    let retry: () -> Void

    var body: some View {
        NumiBottomSheet(title: NumiLocalized.string("statement.file.title"),
                        accessibilityPrefix: "statement.problem", onDismiss: close) {
            VStack(spacing: NumiSpacing.s4) {
                VStack(alignment: .leading, spacing: NumiSpacing.s3) {
                    HStack(spacing: NumiSpacing.s2) {
                        NumiSymbol(systemName: "exclamationmark.triangle", size: 23)
                            .foregroundStyle(NumiColor.expenseText)
                        Text(problem.reason)
                            .font(NumiFont.bodyStrong)
                            .foregroundStyle(NumiColor.textPrimary)
                            .accessibilityIdentifier("statement.problem.reason")
                        Spacer(minLength: 0)
                        if let line = problem.line {
                            Text("#" + String(line)).numiBadge()
                                .accessibilityIdentifier("statement.problem.line")
                        }
                    }
                    NumiInsetDivider(leadingInset: 0)
                    Text(problem.advice)
                        .font(NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(NumiSpacing.s4)
                .numiCard()
                Button(NumiLocalized.string("statement.file.retry"), action: retry)
                    .buttonStyle(NumiActionStyle())
                    .accessibilityIdentifier("statement.problem.retry")
            }
            .padding(NumiSpacing.s4)
        }
        .presentationDetents([.height(300), .large])
    }
}
