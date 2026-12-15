import Combine
import CryptoKit
import Foundation
import NumiCore
import Security

protocol AutomaticBackupCredentials: Sendable {
    func read() async throws -> String
    func save(_ password: String) async throws
    func clear() async throws
}

private struct BackupKeychain: AutomaticBackupCredentials {
    let account: String

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.local.Numi.automatic-backup",
         kSecAttrAccount as String: account,
         kSecAttrSynchronizable as String: false]
    }

    func read() throws -> String {
        var request = query
        request[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data, let password = String(data: data, encoding: .utf8),
              !password.isEmpty else { throw BackupError.encryptionFailed }
        return password
    }

    func save(_ password: String) throws {
        let attributes: [String: Any] = [
            kSecValueData as String: Data(password.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let request = query.merging(attributes) { _, new in new }
        var status = SecItemAdd(request as CFDictionary, nil)
        if status == errSecDuplicateItem {
            status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        }
        guard status == errSecSuccess else { throw BackupError.encryptionFailed }
    }

    func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw BackupError.encryptionFailed }
    }
}

@MainActor
public final class AutomaticBackupController: ObservableObject {
    public static let shared = AutomaticBackupController()

    @Published private(set) var copies: [AutomaticBackupStore.Copy] = []
    @Published private(set) var days: Int
    @Published private(set) var busy = false
    @Published private(set) var failed = false
    private let store: AutomaticBackupStore
    private let keychain: any AutomaticBackupCredentials
    private let preference: String
    private let defaults: UserDefaults
    private let access: @MainActor () -> Access

    enum Access { case checking, paused, migrating, available }

    var availability: Access { access() }

    private convenience init() {
        let environment = ProcessInfo.processInfo.environment
        let namespace = ["NUMI_UI_TEST_STORE_ID", "NUMI_DEV_STORE_ID"].compactMap { key -> String? in
            guard let id = environment[key], !id.isEmpty else { return nil }
            return SHA256.hash(data: Data((key + id).utf8)).map { String(format: "%02x", $0) }.joined()
        }.first
        let account = namespace ?? "primary"
        let base = namespace == nil ? BackupService.recoveryURL.deletingLastPathComponent() : FileManager.default.temporaryDirectory
        self.init(store: AutomaticBackupStore(directory: base.appendingPathComponent("Automatic/\(account)", isDirectory: true)),
                  keychain: BackupKeychain(account: account), defaults: .standard,
                  preference: "numi.automaticBackup.days." + account) {
            let membership = MembershipController.shared
            guard membership.hasResolvedStatus else { return .checking }
            guard membership.decision(for: .openEncryptedBackup) == .granted else { return .paused }
            return CloudMigrationTransferService.shared.isMigrationPending ? .migrating : .available
        }
    }

    init(store: AutomaticBackupStore, keychain: any AutomaticBackupCredentials, defaults: UserDefaults,
         preference: String, access: @escaping @MainActor () -> Access) {
        self.store = store
        self.keychain = keychain
        self.defaults = defaults
        self.preference = preference
        self.access = access
        days = defaults.integer(forKey: preference)
        refresh()
    }

    @discardableResult
    func refresh() -> Bool {
        do {
            copies = try store.copies()
            return true
        } catch {
            failed = true
            return false
        }
    }

    private var canWrite: Bool {
        !busy && AutomaticBackupStore.intervals.contains(days) && availability == .available
    }

    public func runIfDue(export: () -> BookkeepingSnapshot) async {
        guard canWrite, refresh(),
              AutomaticBackupStore.schedule(days: days, copies: copies)?.isDue == true else { return }
        await write(export: export)
    }

    func changeInterval(to newDays: Int) {
        guard canWrite, AutomaticBackupStore.intervals.contains(newDays), newDays != days else { return }
        defaults.set(newDays, forKey: preference)
        days = newDays
    }

    @discardableResult
    func backUpNow(export: () -> BookkeepingSnapshot) async -> Bool {
        guard canWrite else { return false }
        return await write(export: export)
    }

    func enable(days: Int, password: String, export: () -> BookkeepingSnapshot) async {
        guard self.days == 0, !busy else { return }
        guard AutomaticBackupStore.intervals.contains(days),
              !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              availability == .available else { failed = true; return }
        guard await write(export: export, newPassword: password) else { return }
        defaults.set(days, forKey: preference)
        self.days = days
    }

    @discardableResult
    private func write(export: () -> BookkeepingSnapshot, newPassword: String? = nil) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            let snapshot = try LedgerBackup(defaults: defaults).capture(export())
            copies = try await Task.detached(priority: .utility) { [store, keychain] in
                if let newPassword { try await keychain.save(newPassword) }
                do {
                    let password = try await keychain.read()
                    return try store.create(snapshot, password: password)
                } catch {
                    if newPassword != nil { try? await keychain.clear() }
                    throw error
                }
            }.value
            failed = false
            return true
        } catch {
            failed = true
            refresh()
            return false
        }
    }

    func disable() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await Task.detached(priority: .utility) { [keychain] in try await keychain.clear() }.value
            defaults.removeObject(forKey: preference)
            days = 0
            failed = false
        } catch { failed = true }
    }

    func remove(_ copy: AutomaticBackupStore.Copy) {
        guard !busy else { return }
        do {
            try store.remove(copy)
            refresh()
        } catch { failed = true }
    }
}
