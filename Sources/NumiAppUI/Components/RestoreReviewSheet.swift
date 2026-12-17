import SwiftUI
import NumiCore

struct RestoreReview: Identifiable {
    enum Source { case json, encrypted, recoveryPoint }

    let id = UUID()
    let source: Source
    let incoming: BookkeepingSnapshot
    let current: BookkeepingSnapshot

    init(source: Source, incoming: BookkeepingSnapshot, current: BookkeepingSnapshot) throws {
        try incoming.validateForRestore()
        self.source = source
        self.incoming = incoming
        self.current = current
    }

    var actionTitle: String {
        switch source {
        case .json: NumiLocalized.string("nm.restore.jsonAction")
        case .encrypted: NumiLocalized.string("nm.restore")
        case .recoveryPoint: NumiLocalized.string("io.import.restore.confirm.action")
        }
    }

    var warning: String {
        switch source {
        case .json: NumiLocalized.string("nm.restore.jsonWarning")
        case .encrypted: NumiLocalized.string("nm.restore.info")
        case .recoveryPoint: NumiLocalized.string("io.import.restore.confirm.message")
        }
    }
}

struct RestoreReviewSheet: View {
    let review: RestoreReview
    let cancel: () -> Void
    let confirm: () -> Void

    var body: some View {
        NumiBottomSheet(title: NumiLocalized.string("nm.restore.review"), accessibilityPrefix: "restore.review",
                        dismissTitle: NumiLocalized.string("common.cancel"), onDismiss: cancel) {
            VStack(alignment: .leading, spacing: NumiSpacing.s4) {
                summary(review.current, title: "nm.restore.device", icon: "doc.text")
                summary(review.incoming, title: "nm.restore.file", icon: "square.and.arrow.down")
                Text(review.warning)
                    .font(NumiFont.footnote)
                    .foregroundStyle(NumiColor.textSecondary)
                Button(review.actionTitle, role: .destructive, action: confirm)
                    .buttonStyle(NumiActionStyle(destructive: true))
                    .accessibilityIdentifier("restore.review.replace")
            }
            .padding(NumiSpacing.s4)
        }
        .presentationDetents([.height(540), .large])
    }

    private func summary(_ snapshot: BookkeepingSnapshot, title: String, icon: String) -> some View {
        let latest = snapshot.transactions.lazy.map(\.occurredAt).max()?.formatted(date: .numeric, time: .omitted)
        return VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            HStack {
                NumiSymbol(systemName: icon, size: 20).numiIconTile(size: 32)
                Text(NumiLocalized.string(title)).font(NumiFont.bodyStrong)
            }
            Text(NumiLocalized.string("nm.restore.summary", snapshot.ledgers.count, snapshot.transactions.count, latest ?? "—"))
            if review.current.proofs != nil || review.incoming.proofs != nil {
                Text(NumiLocalized.string("extras.pages", snapshot.proofs?.values.reduce(0) { $0 + $1.count } ?? 0))
            }
            if let preferences = snapshot.backupPreferences {
                Text(NumiLocalized.string("nm.restore.extras", preferences.templates.count,
                                          preferences.merchantRules.count, preferences.goals.count + (preferences.wishes?.count ?? 0)))
                    .foregroundStyle(NumiColor.textSecondary)
            } else {
                Text(NumiLocalized.string("nm.restore.legacy")).foregroundStyle(NumiColor.accentDeep)
            }
        }
        .font(NumiFont.bodySmall)
        .foregroundStyle(NumiColor.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(NumiSpacing.s4)
        .numiCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(title)
    }
}
