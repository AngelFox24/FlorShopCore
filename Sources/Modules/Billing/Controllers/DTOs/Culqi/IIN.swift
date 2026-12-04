struct IIN: Codable {
    let object: String
    let bin: String
    let cardBrand: String
    let cardType: String
    let cardCategory: String?
    let issuer: Issuer
    let installmentsAllowed: [Int]
    
    enum CodingKeys: String, CodingKey {
        case object, bin, issuer
        case cardBrand = "card_brand"
        case cardType = "card_type"
        case cardCategory = "card_category"
        case installmentsAllowed = "installments_allowed"
    }
}
