struct CClientDetails: Sendable, Codable {
    let firstName: String
    let lastName: String
    let email: String
    let phoneNumber: String?
    
    enum CodingKeys: String, CodingKey {
        case firstName = "first_name"
        case lastName = "last_name"
        case email
        case phoneNumber = "phone_number"
    }
}
