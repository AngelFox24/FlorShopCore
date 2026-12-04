struct Client: Codable {
    let ip: String
    let ipCountry: String
    let ipCountryCode: String
    let browser: String
    let deviceFingerprint: String?
    let deviceType: String
    
    enum CodingKeys: String, CodingKey {
        case ip, browser
        case ipCountry = "ip_country"
        case ipCountryCode = "ip_country_code"
        case deviceFingerprint = "device_fingerprint"
        case deviceType = "device_type"
    }
}
