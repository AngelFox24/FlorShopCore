struct CCreateOrderResponse: Sendable, Codable {
    let object: String
    let id: String
    let amount: Int
    let paymentCode: String?
    let currencyCode: String
    let description: String
    let orderNumber: String
    let state: String
    
    let totalFee: Int?
    let netAmount: Int?
    let feeDetails: FeeDetails?
    
    let creationDate: Int
    let expirationDate: Int
    let updatedAt: Int?
    let paidAt: Int?
    let availableOn: Int?
    
    let metadata: [String: String]?
    let qr: String?
    let cuotealo: Cuotealo?
    let urlPe: String?
    
    enum CodingKeys: String, CodingKey {
        case object
        case id
        case amount
        case paymentCode = "payment_code"
        case currencyCode = "currency_code"
        case description
        case orderNumber = "order_number"
        case state
        
        case totalFee = "total_fee"
        case netAmount = "net_amount"
        case feeDetails = "fee_details"
        
        case creationDate = "creation_date"
        case expirationDate = "expiration_date"
        case updatedAt = "updated_at"
        case paidAt = "paid_at"
        case availableOn = "available_on"
        
        case metadata
        case qr
        case cuotealo
        case urlPe = "url_pe"
    }
}
