struct CCreateOrderRequest: Sendable, Codable {
    let amount: Int
    let currencyCode: String
    let description: String
    let orderNumber: String
    let expirationDate: Int
    let clientDetails: CClientDetails
    let confirm: Bool?
    let metadata: [String: String]?
    
    init(
        amount: Int,
        currencyCode: String,
        description: String,
        orderNumber: String,
        expirationDate: Int,
        clientDetails: CClientDetails,
        confirm: Bool? = nil,
        metadata: [String: String]? = nil
    ) {
        self.amount = amount
        self.currencyCode = currencyCode
        self.description = description
        self.orderNumber = orderNumber
        self.expirationDate = expirationDate
        self.clientDetails = clientDetails
        self.confirm = confirm
        self.metadata = metadata
    }
    
    enum CodingKeys: String, CodingKey {
        case amount
        case currencyCode = "currency_code"
        case description
        case orderNumber = "order_number"
        case expirationDate = "expiration_date"
        case clientDetails = "client_details"
        case confirm
        case metadata
    }
}
