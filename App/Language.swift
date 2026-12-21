import Foundation

enum AppLanguage: String, Codable, CaseIterable {
    case vi, en

    static var systemDefault: Self {
        Locale.preferredLanguages.first?.hasPrefix("vi") == true ? .vi : .en
    }

    var name: String { self == .vi ? "Tiếng Việt" : "English" }
    var locale: Locale { Locale(identifier: self == .vi ? "vi_VN" : "en_US") }
    var voiceCode: String { self == .vi ? "vi-VN" : "en-US" }

    func text(_ key: String) -> String {
        guard let url = Bundle.main.url(forResource: rawValue, withExtension: "lproj"),
              let bundle = Bundle(url: url) else { return key }
        return bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    func money(_ amount: Int64) -> String {
        amount.formatted(.number.locale(locale)) + " ₫"
    }

    func speech(_ amount: Int64) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .spellOut
        let spoken = formatter.string(from: NSNumber(value: amount)) ?? String(amount)
        return String(format: text("speech.received"), spoken)
    }

    func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")
        formatter.setLocalizedDateFormatFromTemplate("EEE d MMM")
        return formatter.string(from: date)
    }
}
