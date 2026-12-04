struct Cuotealo: Sendable, Codable {
    let installments: Int?
    let amountPerInstallment: Int?
    
    enum CodingKeys: String, CodingKey {
        case installments
        case amountPerInstallment = "amount_per_installment"
    }
}
