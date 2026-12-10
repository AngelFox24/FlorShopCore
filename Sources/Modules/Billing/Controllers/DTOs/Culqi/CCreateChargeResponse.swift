struct CCreateChargeResponse: Sendable, Codable {
    let object: String
    let id: String
    let creationDate: Int64
    let amount: Int
    let amountRefunded: Int
    let currentAmount: Int
    let installments: Int
    let installmentsAmount: Int
    let currencyCode: String
    let email: String
    let description: String
    let source: Source
    let outcome: Outcome
    let fraudScore: Double
    let antifraudDetails: AntifraudDetails
    let dispute: Bool
    let capture: Bool?
    let captureDate: Int64?
    let referenceCode: String
    let authorizationCode: String
    let duplicated: Bool
    let metadata: [String: String]
    let totalFee: Int
    let feeDetails: FeeDetails
    let totalFeeTaxes: Int
    let transferAmount: Int
    let paid: Bool
    let statementDescriptor: String
    let transferId: String?
    
    enum CodingKeys: String, CodingKey {
        case object, id, amount, email, description, source, outcome, dispute, capture, duplicated, metadata, paid
        case creationDate = "creation_date"
        case amountRefunded = "amount_refunded"
        case currentAmount = "current_amount"
        case installments
        case installmentsAmount = "installments_amount"
        case currencyCode = "currency_code"
        case fraudScore = "fraud_score"
        case antifraudDetails = "antifraud_details"
        case captureDate = "capture_date"
        case referenceCode = "reference_code"
        case authorizationCode = "authorization_code"
        case totalFee = "total_fee"
        case feeDetails = "fee_details"
        case totalFeeTaxes = "total_fee_taxes"
        case transferAmount = "transfer_amount"
        case statementDescriptor = "statement_descriptor"
        case transferId = "transfer_id"
    }
}

extension CCreateChargeResponse {
    var isSuccessful: Bool {
        self.outcome.type == "venta_exitosa"
    }
}
