struct VariableFee: Codable {
    let currencyCode: String
    let commission: Double
    let total: Int
    
    enum CodingKeys: String, CodingKey {
        case commission, total
        case currencyCode = "currency_code"
    }
}
