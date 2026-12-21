import Foundation
import Observation
import UserNotifications

@MainActor
@Observable
final class MerchantModel {
    enum SyncState: Equatable {
        case paused, checking, ready, failed(String)
    }

    private(set) var connection: Connection?
    private(set) var ledger = TransferLedger()
    private(set) var demo = false
    private(set) var syncState: SyncState = .paused
    private(set) var notificationPermission: UNAuthorizationStatus = .notDetermined
    private(set) var notificationAlertsEnabled = false
    private(set) var notificationIssue: String?
    private(set) var lastSync: Date?
    private(set) var isRefreshing = false
    private(set) var changingConnection = false
    private(set) var voiceIssue: String?
    private(set) var storageIssue: String?
    var language: AppLanguage {
        didSet { preferences.set(language.rawValue, forKey: "language") }
    }
    var voiceEnabled: Bool {
        didSet {
            preferences.set(voiceEnabled, forKey: "voiceEnabled")
            if !voiceEnabled { voice.stop() }
        }
    }
    var onboardingComplete: Bool {
        didSet { preferences.set(onboardingComplete, forKey: "onboardingComplete") }
    }

    private let service: any TransferService
    private let storage = MerchantStorage()
    private let voice = VoiceAnnouncer()
    private let preferences: UserDefaults
    private var nextCheck: Date?
    private var active = false
    private var firstForegroundCheck: Date?

    init(service: any TransferService = SePayClient(), preferences: UserDefaults = .standard) {
        self.service = service
        self.preferences = preferences
        language = preferences.string(forKey: "language").flatMap(AppLanguage.init(rawValue:)) ?? .systemDefault
        voiceEnabled = preferences.object(forKey: "voiceEnabled") as? Bool ?? true
        onboardingComplete = preferences.bool(forKey: "onboardingComplete")
        restoreConnection()
        if connection == nil && storageIssue == nil && preferences.bool(forKey: "demo") { enterDemo() }
    }

    var isTest: Bool { demo || connection?.environment == .sandbox }
    var canSpeak: Bool { voice.voice(for: language) != nil }

    var canNotify: Bool {
        switch notificationPermission {
        case .authorized, .provisional, .ephemeral: true
        default: false
        }
    }

    func restoreConnection() {
        guard connection == nil, !demo else { return }
        do {
            if let stored = try storage.loadConnection() {
                ledger = try storage.loadLedger(for: stored.id)
                connection = stored
            }
            storageIssue = nil
        } catch {
            storageIssue = "error.storage"
        }
    }

    func discover(token: String, environment: SePayEnvironment) async throws -> [BankAccount] {
        try await service.accounts(token: token, environment: environment)
    }

    func connect(token: String, environment: SePayEnvironment, account: BankAccount) async throws {
        guard connection == nil, !changingConnection else { return }
        changingConnection = true
        defer { changingConnection = false }

        let baseline = try await service.recent(token: token, environment: environment, accountID: account.id)
        try Task.checkCancellation()

        let new = Connection(id: UUID(), account: account, token: token, environment: environment)
        var initial = TransferLedger()
        _ = initial.apply(baseline)
        try storage.saveLedger(initial, for: new.id)
        do {
            try storage.saveConnection(new)
        } catch {
            try? storage.removeLedger(for: new.id)
            throw error
        }

        demo = false
        preferences.removeObject(forKey: "demo")
        onboardingComplete = false
        ledger = initial
        connection = new
        storageIssue = nil
        lastSync = .now
        nextCheck = nil
        syncState = .ready
    }

    func watch() async {
        while connection != nil && !Task.isCancelled {
            await refresh()
            let interval = max(5, nextCheck?.timeIntervalSinceNow ?? 0)
            do {
                try await Task.sleep(for: .seconds(interval))
            } catch { return }
        }
    }

    func refresh() async {
        guard active, let current = connection, !isRefreshing, !changingConnection else { return }
        if let nextCheck, nextCheck > .now { return }
        isRefreshing = true
        if syncState == .paused { syncState = .checking }
        defer { isRefreshing = false }

        do {
            let batch: TransferBatch
            if let cursor = ledger.cursor {
                batch = try await service.changes(
                    token: current.token, environment: current.environment, accountID: current.account.id, since: cursor
                )
            } else {
                batch = try await service.recent(
                    token: current.token, environment: current.environment, accountID: current.account.id
                )
            }
            try Task.checkCancellation()
            guard active, connection?.id == current.id, !changingConnection else { return }
            var updated = ledger
            let announcements = updated.apply(batch)
            if !updated.transfers.elementsEqual(ledger.transfers) || updated.cursor != ledger.cursor || !ledger.initialized {
                try storage.saveLedger(updated, for: current.id)
            }
            ledger = updated
            lastSync = .now
            syncState = .ready
            nextCheck = nil
            let activeSince = firstForegroundCheck
            firstForegroundCheck = nil
            for payment in announcements where activeSince.map({ payment.date >= $0 }) ?? true {
                guard active, !Task.isCancelled, connection?.id == current.id else { break }
                await announce(payment, isTest: current.environment == .sandbox)
            }
        } catch {
            guard !Task.isCancelled, connection?.id == current.id else { return }
            syncState = .failed(Self.message(for: error))
            if case SePayError.rateLimited(let seconds) = error {
                nextCheck = .now.addingTimeInterval(seconds)
            } else {
                nextCheck = .now.addingTimeInterval(20)
            }
        }
    }

    func enterDemo() {
        guard connection == nil, !demo else { return }
        let now = Date.now
        let samples = [
            BankTransfer(id: "demo-1", date: now, amount: 185_000, content: nil, reference: "DEMO-01", accountID: "demo"),
            BankTransfer(id: "demo-2", date: now.addingTimeInterval(-90), amount: 75_000, content: nil, reference: "DEMO-02", accountID: "demo"),
            BankTransfer(id: "demo-3", date: now.addingTimeInterval(-180), amount: 240_000, content: nil, reference: "DEMO-03", accountID: "demo")
        ]
        ledger = TransferLedger()
        _ = ledger.apply(TransferBatch(transfers: samples, cursor: nil))
        demo = true
        preferences.set(true, forKey: "demo")
        onboardingComplete = true
    }

    func demoPayment() {
        guard demo else { return }
        let payment = BankTransfer(id: UUID().uuidString, date: .now, amount: 120_000, content: nil, reference: nil, accountID: "demo")
        _ = ledger.apply(TransferBatch(transfers: [payment], cursor: nil))
        Task {
            guard demo, active else { return }
            await announce(payment, isTest: true)
        }
    }

    private func announce(_ payment: BankTransfer, isTest: Bool) async {
        let spoke = voiceEnabled && voice.speak(payment.amount, language: language)
        if voiceEnabled {
            voiceIssue = spoke ? nil : (canSpeak ? "error.audio" : "error.voice")
        }
        await showNotification(id: payment.id, amount: payment.amount, isTest: isTest, sound: !spoke)
    }

    func testNotification() async {
        await showNotification(id: UUID().uuidString, amount: 120_000, isTest: true, sound: true)
    }

    private func showNotification(id: String, amount: Int64, isTest: Bool, sound: Bool) async {
        guard canNotify else { return }
        do {
            try await LocalPaymentNotifications.show(
                id: id,
                title: language.text(isTest ? "notification.sampleTitle" : "notification.receivedTitle"),
                message: "+" + language.money(amount),
                sound: sound
            )
            notificationIssue = nil
        } catch {
            notificationIssue = "error.notification"
        }
    }

    func testVoice(amount: Int64 = 120_000) {
        voiceIssue = voice.speak(amount, language: language) ? nil : (canSpeak ? "error.audio" : "error.voice")
    }

    func stopVoice() { voice.stop() }

    func setActive(_ value: Bool) {
        guard active != value else { return }
        active = value
        if value {
            firstForegroundCheck = Date(timeIntervalSince1970: floor(Date.now.timeIntervalSince1970))
        } else {
            syncState = .paused
            stopVoice()
        }
    }

    func updateNotificationSettings() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationPermission = settings.authorizationStatus
        notificationAlertsEnabled = settings.alertSetting == .enabled
    }

    func askForNotifications() async throws {
        _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        await updateNotificationSettings()
    }

    func disconnect() throws {
        guard let current = connection, !changingConnection else { return }

        try storage.removeLedger(for: current.id)
        try storage.deleteConnection()
        voice.stop()
        let notifications = UNUserNotificationCenter.current()
        notifications.removeAllPendingNotificationRequests()
        notifications.removeAllDeliveredNotifications()
        connection = nil
        ledger = TransferLedger()
        lastSync = nil
        nextCheck = nil
        syncState = .paused
        onboardingComplete = false
    }

    static func message(for error: Error) -> String {
        switch error {
        case SePayError.unauthorized: "error.token"
        case SePayError.rateLimited: "error.rate"
        case SePayError.serviceUnavailable: "error.service"
        case SePayError.unexpectedResponse, is DecodingError: "error.response"
        case is StorageError: "error.storage"
        default: "error.network"
        }
    }
}
