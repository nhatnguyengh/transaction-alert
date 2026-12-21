import Foundation

struct TransferLedger: Codable, Sendable {
    private(set) var cursor: String?
    private(set) var transfers: [BankTransfer] = []
    private(set) var initialized = false

    mutating func apply(_ batch: TransferBatch) -> [BankTransfer] {
        var knownIDs = Set(transfers.map(\.id))
        let additions = batch.transfers.filter { knownIDs.insert($0.id).inserted }
        let announcements = initialized ? additions.sorted(by: Self.oldestFirst) : []
        transfers = (additions + transfers).sorted { Self.oldestFirst($1, $0) }
        cursor = batch.cursor
        initialized = true
        return announcements
    }

    func todaysTransfers(now: Date = .now) -> [BankTransfer] {
        var calendar = Calendar(identifier: .gregorian)
        if let vietnam = TimeZone(identifier: "Asia/Ho_Chi_Minh") { calendar.timeZone = vietnam }
        return transfers.filter { calendar.isDate($0.date, inSameDayAs: now) }
    }

    private static func oldestFirst(_ lhs: BankTransfer, _ rhs: BankTransfer) -> Bool {
        if lhs.date == rhs.date { return lhs.id < rhs.id }
        return lhs.date < rhs.date
    }
}
