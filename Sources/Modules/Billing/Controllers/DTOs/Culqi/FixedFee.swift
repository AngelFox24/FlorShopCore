struct FixedFee: Codable {
    let amount: Int
    let exchangeRateCurrencyCode: String
    let currencyCode: String
    let exchangeRate: Double
    let total: Int

    enum CodingKeys: String, CodingKey {
        case amount
        case exchangeRateCurrencyCode = "exchange_rate_currency_code"
        case currencyCode = "currency_code"
        case exchangeRate = "exchange_rate"
        case total
    }
}
