import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum CurrencyRateService {

    struct RateTable {
        let base: String
        let date: Date
        let values: [String: RateQuote]
    }

    struct RateQuote {
        let rate: Decimal
        let date: Date
    }

    private struct RateRow: Decodable {
        let base: String
        let quote: String
        let rate: Double
        let date: String
    }

    static func fetchRates(
        base: String,
        on date: Date? = nil
    ) async throws -> RateTable {

        var components = URLComponents(string: "https://api.frankfurter.dev/v2/rates")!
        components.queryItems = [URLQueryItem(name: "base", value: base)]
        if let date {
            components.queryItems?.append(
                URLQueryItem(name: "date", value: dateString(date))
            )
        }

        guard let url = components.url else {
            throw RateError.invalidURL
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw RateError.unavailable
        }

        let payload = try JSONDecoder().decode([RateRow].self, from: data)
        guard let first = payload.first,
              let observedDate = parseDate(first.date) else {
            throw RateError.invalidResponse
        }

        var values: [String: RateQuote] = [:]
        for row in payload where row.base == base {
            if let decimal = Decimal(string: String(row.rate)),
               decimal > 0,
               let rowDate = parseDate(row.date) {
                values[row.quote] = RateQuote(
                    rate: decimal,
                    date: rowDate
                )
            }
        }

        return RateTable(
            base: first.base,
            date: observedDate,
            values: values
        )
    }

    private static func dateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static func parseDate(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: value)
    }

    enum RateError: LocalizedError {
        case invalidURL
        case unavailable
        case invalidResponse

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "The exchange-rate request could not be created."
            case .unavailable:
                return "Reference exchange rates are temporarily unavailable."
            case .invalidResponse:
                return "The exchange-rate service returned an invalid response."
            }
        }
    }
}
