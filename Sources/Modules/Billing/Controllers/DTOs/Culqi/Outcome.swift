struct Outcome: Codable {
    let type: String
    let code: String
    let merchantMessage: String
    let userMessage: String
    
    enum CodingKeys: String, CodingKey {
        case type, code
        case merchantMessage = "merchant_message"
        case userMessage = "user_message"
    }
}
