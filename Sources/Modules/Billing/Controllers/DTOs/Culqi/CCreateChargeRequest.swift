struct CCreateChargeRequest: Sendable, Codable {
    let amount: Int
    let currency_code: String
    let email: String
    let source_id: String
    let capture: Bool?
    let description: String?
    let installments: Int?
    let metadata: [String: String]?
    let antifraud_details: AntifraudDetails?
    let authentication_3DS: Authentication3DS?
}
