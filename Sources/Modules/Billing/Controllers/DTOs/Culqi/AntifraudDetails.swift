struct AntifraudDetails: Codable {
    let firstName: String
    let lastName: String
    let address: String?
    let addressCity: String?
    let countryCode: String?
    let phone: String?
    let object: String
    
    enum CodingKeys: String, CodingKey {
        case object, address, phone
        case firstName = "first_name"
        case lastName = "last_name"
        case addressCity = "address_city"
        case countryCode = "country_code"
    }
}
