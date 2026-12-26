import Vapor
import Fluent
import FlorShopDTOs

final class AuthorizationCode: Model, @unchecked Sendable {
    static let schema = "authorization_codes"
    @ID(key: .id) var id: UUID?
    @Field(key: "code") var code: String
    @Field(key: "exchange_code") var exchangeCode: String
    @Field(key: "email") var email: String
    @Field(key: "provider") var provider: AuthProvider
    @Field(key: "provider_id") var providerId: String
    @OptionalField(key: "name") var name: String?
    @OptionalField(key: "picture") var picture: String?
    @Field(key: "is_exchanged") var isExchanged: Bool
    @Field(key: "is_used_for_registration") var isUsedForRegistration: Bool
    @Field(key: "expired_at") var expiredAt: Date
    @Field(key: "exchange_expired_at") var exchangeExpiredAt: Date
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    
    init() {}
    
    init(
        code: String,
        exchangeCode: String,
        email: String,
        provider: AuthProvider,
        providerId: String,
        name: String?,
        picture: String?,
        expiredAt: Date,
        exchangeExpiredAt: Date
    ) {
        self.code = code
        self.exchangeCode = exchangeCode
        self.email = email
        self.provider = provider
        self.providerId = providerId
        self.name = name
        self.picture = picture
        self.isExchanged = false
        self.isUsedForRegistration = false
        self.expiredAt = expiredAt
        self.exchangeExpiredAt = exchangeExpiredAt
    }
}
extension AuthorizationCode {
    static func find(code: String, on db: any Database) async throws -> AuthorizationCode? {
        try await query(on: db)
            .filter(\.$code == code)
            .first()
    }
    static func exchange(code: String, on db: any Database) async throws -> String {
        guard let authorizationCode = try await query(on: db)
            .filter(\.$code == code)
            .first() else {
            throw APIError.auth(.authorizationCodeNotFound, message: "Authorization code not found")
        }
        guard authorizationCode.expiredAt > Date() else {
            try await authorizationCode.delete(on: db)
            throw APIError.auth(.authorizationCodeExpired, message: "Authorization code expired")
        }
        guard !authorizationCode.isExchanged else {
            throw APIError.auth(.authorizationCodeAlreadyExchanged, message: "Authorization code already exchanged")
        }

        authorizationCode.isExchanged = true
        authorizationCode.exchangeExpiredAt = Date().addingTimeInterval(15 * 60)
        try await authorizationCode.save(on: db)
        return authorizationCode.exchangeCode
    }

    static func useForRegistration(exchangeCode: String, on db: any Database) async throws -> AuthorizationCode {
        guard let authorizationCode = try await query(on: db)
            .filter(\.$exchangeCode == exchangeCode)
            .first() else {
            throw APIError.auth(.exchangeCodeNotFound, message: "Exchange code not found")
        }
        guard authorizationCode.exchangeExpiredAt > Date() else {
            try await authorizationCode.delete(on: db)
            throw APIError.auth(.exchangeCodeExpired, message: "Exchange code expired")
        }
        guard authorizationCode.isExchanged else {
            throw APIError.auth(.exchangeCodeNotExchanged, message: "Authorization code has not been exchanged")
        }
        guard !authorizationCode.isUsedForRegistration else {
            throw APIError.auth(.exchangeCodeAlreadyUsed, message: "Exchange code already used")
        }

        authorizationCode.isUsedForRegistration = true
        try await authorizationCode.save(on: db)
        return authorizationCode
    }
}
