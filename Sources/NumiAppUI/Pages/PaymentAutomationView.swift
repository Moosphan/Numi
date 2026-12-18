import SwiftUI
import NumiCore

/// No payment input is retained when leaving this page. A preview never invokes the writer.
struct PaymentAutomationView: View {
    let ledger: Ledger
    @State private var source = PaymentSource.sms
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            NumiFormGroup {
                NumiMenuRow(title: copy("source"), icon: "message", selection: $source,
                            values: PaymentSource.allCases, id: "payments.source") { copy($0.rawValue) }
            }
            PaymentRuleView(ledger: ledger, source: source)
                .id(source.key(ledger.id))
                .transition(reduce ? .identity : .opacity)
        }
        .animation(NumiMotion.feedback(reduce: reduce), value: source)
    }
}

private func copy(_ key: String) -> String { NumiLocalized.string("payments." + key) }

private struct PaymentRuleView: View {
    let ledger: Ledger
    let source: PaymentSource
    @AppStorage("app.privacy.lockEnabled") private var locked = false
    @AppStorage private var rule: String
    @AppStorage private var counters: Data
    @Environment(\.privacyAmountDisplayPolicy) private var privacy
    @Environment(\.scenePhase) private var phase
    @State private var authorize = false
    @State private var input = ""
    @State private var matched: PaymentMessage?
    @State private var tried = false
    @FocusState private var focused: Bool

    init(ledger: Ledger, source: PaymentSource) {
        self.ledger = ledger
        self.source = source
        let key = source.key(ledger.id)
        _rule = AppStorage(wrappedValue: ForwardingMode.off.rawValue, key)
        _counters = AppStorage(wrappedValue: Data(), key + ".diagnostics")
    }

    private var mode: Binding<ForwardingMode> {
        Binding(get: { ForwardingMode(rawValue: rule) ?? .off }, set: { value in
            if value == .smart { authorize = true }
            else { rule = value.rawValue }
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            if source.available {
                NumiFormGroup {
                    NumiMenuRow(title: ledger.localizedDisplayName, icon: "book", selection: mode,
                                values: ForwardingMode.allCases, id: "payments.mode") { copy($0.rawValue) }
                        .disabled(locked)
                    hint(locked ? "locked" : mode.wrappedValue.rawValue + "Hint")
                        .padding(.bottom, NumiSpacing.s2)
                    if mode.wrappedValue == .diagnose {
                        Divider()
                        diagnostics
                    }
                }
            } else {
                HStack(alignment: .top) {
                    PicnicIcon(name: "info", size: 22)
                    hint("unsupported").accessibilityIdentifier("payments.unsupported")
                }.padding(NumiSpacing.s4).numiCard()
            }
            if source.available {
                VStack(alignment: .leading, spacing: NumiSpacing.s2) {
                    Text(copy("how")).font(NumiFont.bodyStrong)
                    hint(source == .sms ? "triggerSMS" : "triggerApp")
                    hint("pass")
                    hint(source.isBank ? "bankHint" : "walletHint")
                    hint("trouble")
                }.padding(NumiSpacing.s4).numiCard()
            }
            preview
            hint("privacy")
        }
        .numiPrompt(copy("consent"), isPresented: $authorize,
                    message: [ledger.localizedDisplayName, copy(source.rawValue), copy("risk")].joined(separator: "\n"),
                    confirm: copy("enable"), icon: "shield", action: {
            guard !locked, source.available else { return }
            rule = ForwardingMode.smart.rawValue
        })
        .onChange(of: phase) { _, value in
            if value != .active { clear() }
        }
        .onDisappear(perform: clear)
    }

    private func hint(_ key: String) -> some View {
        Text(copy(key)).font(NumiFont.bodySmall).foregroundStyle(NumiColor.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
    }

    private var diagnostics: some View {
        let stats = ForwardingDiagnostics.read(counters)
        return VStack(alignment: .leading, spacing: NumiSpacing.s2) {
            HStack {
                metric("received", stats.received)
                metric("recognized", stats.recognized)
                metric("repeated", stats.repeated)
            }
            hint("coverage")
            Button(copy("reset")) { counters = Data() }
                .font(NumiFont.bodyStrong).frame(minHeight: 44)
                .buttonStyle(NumiPressStyle()).disabled(stats.received == 0)
        }.padding(.vertical, NumiSpacing.s2)
    }

    private func metric(_ key: String, _ value: Int) -> some View {
        VStack {
            Text(String(value)).font(NumiFont.title).accessibilityIdentifier("payments." + key)
            Text(copy(key)).font(NumiFont.footnote)
        }.frame(maxWidth: .infinity)
    }

    private var messageText: Binding<String> {
        Binding(get: { input }, set: { value in
            input = value.utf8.count <= 2048 ? value : ""
            matched = nil
            tried = false
        })
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: NumiSpacing.s3) {
            HStack {
                Text(copy("preview")).font(NumiFont.bodyStrong)
                Spacer()
                Button {
                    input = copy(source.rawValue + "Sample")
                    check()
                } label: {
                    Text(copy("sample")).font(NumiFont.bodyStrong)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(NumiPressStyle()).accessibilityIdentifier("payments.sample")
            }
            hint("demo")
            HStack(spacing: NumiSpacing.s2) {
                Group {
                    if privacy.isHidden {
                        SecureField(copy("input"), text: messageText)
                    } else {
                        TextField(copy("input"), text: messageText, axis: .vertical).lineLimit(1...5)
                    }
                }.textFieldStyle(.plain).font(NumiFont.bodySmall).focused($focused)
                    .disableAutocorrection(true).padding(.vertical, NumiSpacing.s2)
                    .accessibilityIdentifier("payments.input")
                if !input.isEmpty {
                    Button(action: clear) {
                        PicnicIcon(name: "close", size: 18)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(NumiPressStyle())
                    .accessibilityLabel(copy("clear")).accessibilityIdentifier("payments.clear")
                }
            }
            .padding(.leading, NumiSpacing.s3)
            .padding(.trailing, input.isEmpty ? NumiSpacing.s3 : 0)
            .numiField(active: focused)
            if tried {
                if let matched {
                    VStack(alignment: .leading, spacing: NumiSpacing.s1) {
                        Text(privacy.display(matched.amount)).font(NumiFont.amount).accessibilityIdentifier("payments.amount")
                        if !privacy.isHidden {
                            Text([matched.merchant, matched.lastFour.map { "•••• " + $0 },
                                  matched.occurredAt?.formatted(.dateTime.year().month().day().hour().minute().locale(NumiLocalized.currentLocale))]
                                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(NumiFont.bodySmall)
                        }
                        hint("matched")
                    }
                } else {
                    hint("filtered").accessibilityIdentifier("payments.filtered")
                }
            }
            Button(copy("check"), action: check)
                .buttonStyle(NumiActionStyle(primary: false, icon: "search"))
                .disabled(input.isEmpty).accessibilityIdentifier("payments.check")
        }.padding(NumiSpacing.s4).numiCard()
    }

    private func clear() {
        focused = false
        input = ""
        matched = nil
        tried = false
    }

    private func check() {
        focused = false
        matched = PaymentMessage(input, source: source)
        tried = true
    }
}
