struct Issuer: Codable {
    let name: String
    let country: String
    let countryCode: String
    let website: String
    let phoneNumber: String
    
    enum CodingKeys: String, CodingKey {
        case name, country, website
        case countryCode = "country_code"
        case phoneNumber = "phone_number"
    }
}
