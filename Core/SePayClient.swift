import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct BankAccount: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let number: String
    let bank: String
    let holder: String?

    var maskedNumber: String { "•••• " + String(number.suffix(4)) }

    enum CodingKeys: String, CodingKey {
        case id
        case number = "account_number"
        case bank = "bank_short_name"
        case holder = "account_holder_name"
    }
}

struct BankTransfer: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let date: Date
    let amount: Int64
    let content: String?
    let reference: String?
    let accountID: String

    enum CodingKeys: String, CodingKey {
        case id
        case date = "transaction_date"
        case amount = "amount_in"
        case content = "transaction_content"
        case reference = "reference_number"
        case accountID = "bank_account_id"
    }
}

enum SePayEnvironment: String, Codable, CaseIterable, Sendable {
    case production
    case sandbox

    var host: String {
        switch self {
        case .production: "userapi.sepay.vn"
        case .sandbox: "userapi-sandbox.sepay.vn"
        }
    }
}

enum SePayError: Error, Equatable {
    case unauthorized
    case rateLimited(seconds: Double)
    case serviceUnavailable
    case unexpectedResponse
}

struct TransferBatch: Sendable {
    let transfers: [BankTransfer]
    let cursor: String?
}

protocol TransferService: Sendable {
    func accounts(token: String, environment: SePayEnvironment) async throws -> [BankAccount]
    func recent(token: String, environment: SePayEnvironment, accountID: String) async throws -> TransferBatch
    func changes(token: String, environment: SePayEnvironment, accountID: String, since cursor: String) async throws -> TransferBatch
}

actor SePayClient: TransferService {
    private struct Response<Item: Decodable>: Decodable {
        let status: String
        let data: [Item]
        let meta: Meta
    }

    private struct Meta: Decodable {
        let pagination: Pagination
    }

    private struct Pagination: Decodable {
        let currentPage: Int
        let hasMore: Bool

        enum CodingKeys: String, CodingKey {
            case currentPage = "current_page"
            case hasMore = "has_more"
        }
    }

    private final class RejectRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }

    private let session: URLSession
    private let clock = ContinuousClock()
    private var nextRequest: ContinuousClock.Instant?

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 15
            configuration.timeoutIntervalForResource = 25
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            self.session = URLSession(configuration: configuration, delegate: RejectRedirects(), delegateQueue: nil)
        }
    }

    func accounts(token: String, environment: SePayEnvironment) async throws -> [BankAccount] {
        try await allPages("bank-accounts", token: token, environment: environment, query: [])
    }

    func recent(token: String, environment: SePayEnvironment, accountID: String) async throws -> TransferBatch {
        let query = transactionQuery(accountID: accountID, order: "desc")
        let firstPage = query + [URLQueryItem(name: "per_page", value: "100")]
        let response: Response<BankTransfer> = try await request("transactions", token: token, environment: environment, query: firstPage)
        var transfers = response.data

        // If today's receipts fill the recent list, fetch the rest of today's total.
        let dayStart = Self.vietnamDayStart()
        if response.meta.pagination.hasMore, let oldest = transfers.last, oldest.date >= dayStart.date {
            let today = URLQueryItem(name: "transaction_date_from", value: dayStart.query)
            let todayItems: [BankTransfer] = try await allPages("transactions", token: token, environment: environment, query: query + [today])
            transfers.append(contentsOf: todayItems)
        }

        try validateAccount(transfers, accountID: accountID)
        return TransferBatch(transfers: transfers.filter { $0.amount > 0 }, cursor: response.data.first?.id)
    }

    func changes(token: String, environment: SePayEnvironment, accountID: String, since cursor: String) async throws -> TransferBatch {
        let query = transactionQuery(accountID: accountID, order: "asc") + [URLQueryItem(name: "since_id", value: cursor)]
        let items: [BankTransfer] = try await allPages("transactions", token: token, environment: environment, query: query)
        try validateAccount(items, accountID: accountID)
        let newItems = items.filter { $0.id != cursor }
        return TransferBatch(transfers: newItems.filter { $0.amount > 0 }, cursor: newItems.last?.id ?? cursor)
    }

    private func transactionQuery(accountID: String, order: String) -> [URLQueryItem] {
        [
            URLQueryItem(name: "bank_account_id", value: accountID),
            URLQueryItem(name: "transfer_type", value: "in"),
            URLQueryItem(name: "transaction_date_sort", value: order),
            URLQueryItem(name: "timestamp_format", value: "iso8601")
        ]
    }

    private func validateAccount(_ items: [BankTransfer], accountID: String) throws {
        guard items.allSatisfy({ $0.accountID == accountID }) else {
            throw SePayError.unexpectedResponse
        }
    }

    private func allPages<Item: Decodable>(
        _ path: String,
        token: String,
        environment: SePayEnvironment,
        query: [URLQueryItem]
    ) async throws -> [Item] {
        var items: [Item] = []
        var page = 1
        while true {
            let pagination = [
                URLQueryItem(name: "page", value: String(page)),
                URLQueryItem(name: "per_page", value: "100")
            ]
            let response: Response<Item> = try await request(path, token: token, environment: environment, query: query + pagination)
            guard response.meta.pagination.currentPage == page else { throw SePayError.unexpectedResponse }
            items.append(contentsOf: response.data)
            if !response.meta.pagination.hasMore { return items }
            page += 1
        }
    }

    private func request<Item: Decodable>(
        _ path: String,
        token: String,
        environment: SePayEnvironment,
        query: [URLQueryItem]
    ) async throws -> Response<Item> {
        // Pace requests from this device, including sequential pagination.
        while let nextRequest, nextRequest > clock.now {
            try await clock.sleep(until: nextRequest)
        }
        try Task.checkCancellation()
        nextRequest = clock.now.advanced(by: .milliseconds(400))

        var components = URLComponents()
        components.scheme = "https"
        components.host = environment.host
        components.path = "/v2/" + path
        components.queryItems = query
        guard let url = components.url else { throw SePayError.unexpectedResponse }

        var request = URLRequest(url: url)
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SePayError.unexpectedResponse }

        switch http.statusCode {
        case 200:
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .custom { decoder in
                let value = try decoder.singleValueContainer().decode(String.self)
                return try Self.date(from: value)
            }
            let result = try decoder.decode(Response<Item>.self, from: data)
            guard result.status == "success" else { throw SePayError.unexpectedResponse }
            return result
        case 401, 403:
            throw SePayError.unauthorized
        case 429:
            let header = http.value(forHTTPHeaderField: "Retry-After")
            let seconds = header.flatMap(Double.init).flatMap { $0.isFinite && $0 >= 0 ? $0 : nil } ?? 15
            let delay = min(max(seconds, 1), 3_600)
            let retryAt = clock.now.advanced(by: .seconds(delay))
            nextRequest = max(nextRequest ?? retryAt, retryAt)
            throw SePayError.rateLimited(seconds: delay)
        case 500...599:
            throw SePayError.serviceUnavailable
        default:
            throw SePayError.unexpectedResponse
        }
    }

    private static func vietnamDayStart() -> (date: Date, query: String) {
        var calendar = Calendar(identifier: .gregorian)
        if let vietnam = TimeZone(identifier: "Asia/Ho_Chi_Minh") { calendar.timeZone = vietnam }
        let start = calendar.startOfDay(for: .now)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return (start, formatter.string(from: start))
    }

    private static func date(from value: String) throws -> Date {
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: value) { return date }
        iso.formatOptions.insert(.withFractionalSeconds)
        if let date = iso.date(from: value) { return date }

        let local = DateFormatter()
        local.locale = Locale(identifier: "en_US_POSIX")
        local.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")
        local.dateFormat = "yyyy-MM-dd HH:mm:ss"
        if let date = local.date(from: value) { return date }
        throw SePayError.unexpectedResponse
    }
}
