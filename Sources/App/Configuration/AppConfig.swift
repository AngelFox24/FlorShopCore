import Vapor

enum AppConfig {
    static let florShopWebBaseURL = Environment.get(EnvironmentVariables.florShopWebBaseURL.rawValue)!
    static let culquiBaseUrl = "https://api.culqi.com/v2"
}
