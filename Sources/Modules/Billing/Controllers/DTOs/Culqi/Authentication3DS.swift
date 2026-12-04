struct Authentication3DS: Sendable, Codable {
    let xid: String?
    let cavv: String?
    let directoryServerTransactionId: String?
    let eci: String?
    let protocolVersion: String?
}
