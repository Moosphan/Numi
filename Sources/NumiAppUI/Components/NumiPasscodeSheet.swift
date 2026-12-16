import SwiftUI
import LocalAuthentication
import NumiCore

extension LAContext {
    static var numiBiometricSymbol: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return context.biometryType == .touchID ? "touchid" : "faceid"
    }
}

public enum PasscodeMode {
    case setup
    case change
    case verify
}

public struct NumiPasscodeSheet: View {
    @Binding private var isPresented: Bool
    private let mode: PasscodeMode
    private let onVerified: () -> Void

    @State private var passcode: String = ""
    @State private var confirmPasscode: String = ""
    @State private var currentPasscode: String = ""
    @State private var step: PasscodeStep = .enter
    @State private var error: String?

    @AppStorage("app.privacy.passcode") private var storedPasscode: String = ""

    private enum PasscodeStep {
        case enter
        case confirm
        case currentPasscode
    }

    public init(
        isPresented: Binding<Bool>,
        mode: PasscodeMode = .setup,
        onVerified: @escaping () -> Void = {}
    ) {
        self._isPresented = isPresented
        self.mode = mode
        self.onVerified = onVerified
    }

    public var body: some View {
        NumiBottomSheet(
            title: stepTitle,
            contentMode: .fit,
            grabberTopPadding: 5,
            grabberBottomPadding: 0,
            headerBottomPadding: 4,
            accessibilityPrefix: "sheet.passcode",
            dismissTitle: NumiLocalized.string( "common.cancel"),
            onDismiss: {
                isPresented = false
            }
        ) {
            VStack(spacing: NumiSpacing.s2) {
                // Header
                VStack(spacing: NumiSpacing.s2) {
                    NumiSymbol(systemName: "lock.fill", size: 28)
                        .foregroundStyle(NumiColor.accentDeep)

                    Text(stepSubtitle)
                        .font(NumiFont.bodySmall)
                        .foregroundStyle(NumiColor.textTertiary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 0)

                PasscodeDots(count: currentInput.count)
                    .padding(.vertical, NumiSpacing.s2)

                // Error message
                if let error {
                    Text(error)
                        .font(NumiFont.footnote)
                        .foregroundStyle(NumiColor.negativeText)
                        .transition(.opacity)
                }

                PasscodePad(count: currentInput.count, prefix: "sheet.passcode", size: 64,
                            enter: addDigit, delete: deleteDigit)
                .padding(.bottom, NumiSpacing.s4)
            }
            .padding(.horizontal, NumiSpacing.s4)
            .padding(.top, 0)
        }
        .onAppear {
            if mode == .verify {
                step = .enter
            } else if mode == .change {
                step = .currentPasscode
            }
        }
    }

    private var currentInput: String {
        switch step {
        case .enter:
            return passcode
        case .confirm:
            return confirmPasscode
        case .currentPasscode:
            return currentPasscode
        }
    }

    private var stepTitle: String {
        switch mode {
        case .setup:
            return step == .enter ? NumiLocalized.string( "security.set.password") : NumiLocalized.string( "security.confirm.password")
        case .change:
            if step == .currentPasscode {
                return NumiLocalized.string( "security.enter.current")
            }
            return step == .enter ? NumiLocalized.string( "security.set.new") : NumiLocalized.string( "security.confirm.new")
        case .verify:
            return NumiLocalized.string( "security.enter.password")
        }
    }

    private var stepSubtitle: String {
        switch mode {
        case .setup:
            return step == .enter ? NumiLocalized.string( "security.set.6digit") : NumiLocalized.string( "security.confirm.again")
        case .change:
            if step == .currentPasscode {
                return NumiLocalized.string( "security.verify.current")
            }
            return step == .enter ? NumiLocalized.string( "security.set.new.6digit") : NumiLocalized.string( "security.confirm.new.again")
        case .verify:
            return NumiLocalized.string( "security.enter.to.unlock")
        }
    }

    private func addDigit(_ digit: String) {
        error = nil

        switch step {
        case .enter:
            if passcode.count < 6 {
                passcode += digit
                if passcode.count == 6 {
                    handlePasscodeComplete()
                }
            }
        case .confirm:
            if confirmPasscode.count < 6 {
                confirmPasscode += digit
                if confirmPasscode.count == 6 {
                    handleConfirmComplete()
                }
            }
        case .currentPasscode:
            if currentPasscode.count < 6 {
                currentPasscode += digit
                if currentPasscode.count == 6 {
                    handleCurrentPasscodeComplete()
                }
            }
        }
    }

    private func deleteDigit() {
        error = nil

        switch step {
        case .enter:
            if !passcode.isEmpty {
                passcode.removeLast()
            }
        case .confirm:
            if !confirmPasscode.isEmpty {
                confirmPasscode.removeLast()
            }
        case .currentPasscode:
            if !currentPasscode.isEmpty {
                currentPasscode.removeLast()
            }
        }
    }

    private func handlePasscodeComplete() {
        switch mode {
        case .setup:
            step = .confirm
        case .change:
            step = .confirm
        case .verify:
            if passcode == storedPasscode {
                onVerified()
                isPresented = false
            } else {
                error = NumiLocalized.string( "security.wrong.password")
                passcode = ""
            }
        }
    }

    private func handleConfirmComplete() {
        if passcode == confirmPasscode {
            storedPasscode = passcode
            onVerified()
            isPresented = false
        } else {
            error = NumiLocalized.string( "security.password.mismatch")
            passcode = ""
            confirmPasscode = ""
            step = .enter
        }
    }

    private func handleCurrentPasscodeComplete() {
        if currentPasscode == storedPasscode {
            passcode = ""
            step = .enter
        } else {
            error = NumiLocalized.string( "security.current.wrong")
            currentPasscode = ""
        }
    }
}

// MARK: - Lock Screen View

public struct NumiLockScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding private var isLocked: Bool
    @AppStorage("app.privacy.passcode") private var storedPasscode: String = ""
    @AppStorage("app.privacy.lockMethod") private var lockMethod: String = "biometric"

    @State private var showPasscodeEntry = false
    @State private var passcode: String = ""
    @State private var error: String?

    public init(isLocked: Binding<Bool>) {
        self._isLocked = isLocked
    }

    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(NumiCompanion.enabledKey) private var companionEnabled = true

    public var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 18) {
                    if companionEnabled {
                        PicnicIcon(name: "diary", size: showPasscodeEntry ? 84 : 124)
                    } else {
                        NumiSymbol(systemName: "lock.fill", size: 48)
                    }
                    Text(NumiLocalized.string("security.app.locked")).font(NumiFont.title)
                    if showPasscodeEntry {
                        keypad
                    } else {
                        methods
                    }
                }
                .foregroundStyle(NumiColor.textPrimary)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(NumiColor.surfacePage.ignoresSafeArea())
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                passcode = ""
                error = nil
            }
        }
    }

    private var methods: some View {
        VStack(spacing: 12) {
            if lockMethod == "biometric" || lockMethod == "both" {
                Button(action: authenticateWithBiometric) {
                    HStack {
                        NumiSymbol(systemName: LAContext.numiBiometricSymbol, size: 23)
                        Text(biometricTitle)
                    }
                }.buttonStyle(NumiActionStyle())
            }
            if !storedPasscode.isEmpty {
                Button {
                    withAnimation(NumiMotion.panel(reduce: reduceMotion)) {
                        error = nil
                        showPasscodeEntry = true
                    }
                } label: {
                    HStack {
                        NumiSymbol(systemName: "key.fill", size: 23)
                        Text(NumiLocalized.string(lockMethod == "biometric" ? "security.use.passcode" : "security.passcode.unlock"))
                    }
                }.buttonStyle(NumiActionStyle(primary: lockMethod == "passcode"))
            } else if lockMethod == "passcode" {
                Text(NumiLocalized.string("security.missingPIN")).font(NumiFont.body)
            }
            if let error {
                Text(error).font(NumiFont.footnote).foregroundStyle(NumiColor.negativeText)
            }
        }.multilineTextAlignment(.center).frame(maxWidth: 320).padding(.horizontal, 16)
    }

    private var keypad: some View {
        VStack(spacing: 12) {
            PasscodeDots(count: passcode.count)
            Text(error ?? NumiLocalized.string("security.enter.to.unlock"))
                .font(NumiFont.footnote)
                .foregroundStyle(error == nil ? NumiColor.textSecondary : NumiColor.negativeText)
                .multilineTextAlignment(.center)
            PasscodePad(count: passcode.count, prefix: "lock", size: 72, enter: addDigit, delete: {
                if !passcode.isEmpty {
                    passcode.removeLast()
                    error = nil
                }
            }, biometric: lockMethod == "passcode" ? nil : authenticateWithBiometric,
                        biometricTitle: biometricTitle)
        }
        .sensoryFeedback(.error, trigger: error) { _, new in new != nil && !reduceMotion }
    }

    private var biometricTitle: String {
        guard lockMethod != "passcode" else { return "" }
        let context = LAContext()
        var error: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            return context.biometryType == .faceID ? NumiLocalized.string( "security.faceid.unlock") : NumiLocalized.string( "security.touchid.unlock")
        }
        return NumiLocalized.string( "security.biometric.unlock")
    }

    private func addDigit(_ digit: String) {
        error = nil
        if passcode.count < 6 {
            passcode += digit
            if passcode.count == 6 {
                verifyPasscode()
            }
        }
    }

    private func verifyPasscode() {
        if passcode == storedPasscode {
            withAnimation(NumiMotion.panel(reduce: reduceMotion)) {
                isLocked = false
            }
        } else {
            error = NumiLocalized.string( "security.wrong.password")
            passcode = ""
        }
    }

    private func authenticateWithBiometric() {
        let context = LAContext()
        var error: NSError?

        if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) {
            let reason = NumiLocalized.string( "security.verify.to.unlock")
            context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason) { success, _ in
                DispatchQueue.main.async {
                    if success {
                        withAnimation(NumiMotion.panel(reduce: reduceMotion)) {
                            isLocked = false
                        }
                    }
                }
            }
        } else {
            self.error = NumiLocalized.string("setting.lock.biometric.unavailable")
        }
    }
}


private struct PasscodeDots: View {
    let count: Int
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        HStack(spacing: 16) {
            ForEach(0..<6) { index in
                Circle()
                    .fill(index < count ? NumiColor.accentDeep : NumiColor.surfaceCardSubtle)
                    .frame(width: 16, height: 16)
                    .overlay(Circle().strokeBorder(NumiColor.strongStroke, lineWidth: 1))
                    .scaleEffect(index < count && !reduce ? 1.12 : 1)
            }
        }.animation(NumiMotion.press(reduce: reduce), value: count)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(NumiLocalized.string("security.enter.password"))
            .accessibilityValue("\(count) / 6")
    }
}

/// Both modes share layout and hit targets. Only the parent owns the entered digits.
private struct PasscodePad: View {
    let count: Int
    let prefix: String
    let size: CGFloat
    let enter: (String) -> Void
    let delete: () -> Void
    var biometric: (() -> Void)?
    var biometricTitle = ""

    var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<3) { row in
                HStack(spacing: 24) {
                    ForEach(1...3, id: \.self) { col in key(String(row * 3 + col)) }
                }
            }
            HStack(spacing: 24) {
                if let biometric {
                    Button(action: biometric) {
                        NumiSymbol(systemName: LAContext.numiBiometricSymbol, size: 25)
                            .frame(width: size, height: size).contentShape(Rectangle())
                    }.buttonStyle(NumiPressStyle()).accessibilityLabel(biometricTitle)
                } else { Color.clear.frame(width: size, height: size) }
                key("0")
                Button(action: delete) {
                    NumiSymbol(systemName: "delete.left", size: 24)
                        .frame(width: size, height: size).contentShape(Rectangle())
                }.buttonStyle(NumiPressStyle()).disabled(count == 0)
                    .accessibilityLabel(NumiLocalized.string("common.delete"))
                    .accessibilityIdentifier(prefix + ".delete")
            }
        }.foregroundStyle(NumiColor.textPrimary)
    }

    private func key(_ digit: String) -> some View {
        Button { enter(digit) } label: {
            NumiHandwrittenDigit(value: digit)
                .frame(width: size, height: size)
                .background(NumiPaper(fill: NumiColor.surfaceCardSubtle, radius: 19))
                .contentShape(Rectangle())
        }.buttonStyle(NumiPressStyle()).disabled(count >= 6)
            .accessibilityLabel(digit).accessibilityIdentifier(prefix + ".key." + digit)
    }
}
