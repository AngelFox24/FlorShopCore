struct FeeDetails: Codable {
    let fixedFee: FixedFee
    let variableFee: VariableFee
    
    enum CodingKeys: String, CodingKey {
        case fixedFee = "fixed_fee"
        case variableFee = "variable_fee"
    }
}
