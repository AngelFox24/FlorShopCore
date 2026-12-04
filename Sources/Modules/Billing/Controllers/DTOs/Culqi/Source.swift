struct Source: Codable {
    let object: String
    let id: String
    let type: String
    let creationDate: Int64
    let email: String
    let cardNumber: String
    let lastFour: String
    let active: Bool
    let iin: IIN
    let client: Client
    
    enum CodingKeys: String, CodingKey {
        case object, id, type, email, active, iin, client
        case creationDate = "creation_date"
        case cardNumber = "card_number"
        case lastFour = "last_four"
    }
}
