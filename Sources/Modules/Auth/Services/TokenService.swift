import Foundation
import Vapor
import Fluent
import JWT
import FlorShopDTOs
import FlorShopAuthClient

struct TokenService {
    static func generateBaseToken(for employee: Employee, timeInterval: Double = 3600, req: Request) async throws -> String {
        let now = Date()
        let exp = now.addingTimeInterval(timeInterval) // 1 hora
        let payload = BaseTokenPayload(
            subject: employee.employeeCic,
            issuedAt: now,
            expiration: exp
        )
        let token = try await req.jwt.sign(payload, kid: JWKIdentifier(string: JWTKeyID.externalService.rawValue))
        return token
    }
    static func generateInternalServiceToken(for service: InternalService, req: Request) async throws -> InternalTokenResponse {
        guard let iss = Environment.get(EnvironmentVariables.florShopJwtIssuer.rawValue) else {
            throw Abort(.internalServerError, reason: "JWT_ISSUER not configured")
        }
        let now = Date()
        let exp = now.addingTimeInterval(1200) // 20 minutos
        let payload = FlorShopAuthClient.InternalServiceTokenPayload(
            subject: service.serviceName,
            aud: TokenAudience.internalService,
            iss: iss,
            issuedAt: now,
            expiration: exp,
            scope: service.scopes
        )
        let token = try await req.jwt.sign(payload, kid: JWKIdentifier(string: JWTKeyID.externalService.rawValue))
        return InternalTokenResponse(serviceToken: token, expiry: exp)
    }
    static func generateInternalServiceToken(for service: InternalService, app: Application) async throws -> InternalTokenResponse {
        guard let iss = Environment.get(EnvironmentVariables.florShopJwtIssuer.rawValue) else {
            throw Abort(.internalServerError, reason: "JWT_ISSUER not configured")
        }
        let now = Date()
        let exp = now.addingTimeInterval(1200) // 20 minutos
        let payload = FlorShopAuthClient.InternalServiceTokenPayload(
            subject: service.serviceName,
            aud: TokenAudience.internalService,
            iss: iss,
            issuedAt: now,
            expiration: exp,
            scope: service.scopes
        )
        let token = try await Self.signPayload(payload, kid: JWKIdentifier(string: JWTKeyID.externalService.rawValue), app: app)
        return InternalTokenResponse(serviceToken: token, expiry: exp)
    }
    static func signPayload(_ payload: InternalServiceTokenPayload, kid: JWKIdentifier, app: Application) async throws -> String {
        try await app.jwt.keys.sign(payload, kid: kid)
    }
    static func generateScopedToken(employeeSubsidiary: EmployeeSubsidiary, req: Request) async throws -> String {
        guard let aud = Environment.get(EnvironmentVariables.florShopJwtAudience.rawValue),
              let iss = Environment.get(EnvironmentVariables.florShopJwtIssuer.rawValue)
        else {
            throw Abort(.internalServerError, reason: "JWT_AUDIENCE or JWT_ISSUER not configured")
        }
        let now = Date()
        let exp = now.addingTimeInterval(3600) // 1 hora
        let employee = try await employeeSubsidiary.$employee.get(on: req.db)
        let subsidiary = try await employeeSubsidiary.$subsidiary.get(on: req.db)
        let company = try await subsidiary.$company.get(on: req.db)
        let owner = try await company.$owner.get(on: req.db)
        let payload = ScopedTokenPayload(
            subject: employee.employeeCic,
            aud: aud,
            companyCic: company.companyCic,
            subsidiaryCic: subsidiary.subsidiaryCic,
            isOwner: owner.employeeCic == employee.employeeCic,
            iss: iss,
            issuedAt: now,
            expiration: exp
        )
        let token = try await req.jwt.sign(payload, kid: JWKIdentifier(string: JWTKeyID.externalService.rawValue))
        return token
    }
    static func getRefreshScopedToken(employeeSubsidiary: EmployeeSubsidiary, req: Request) async throws -> String {
        let subsidiary = try await employeeSubsidiary.$subsidiary.get(on: req.db)
        let employee = try await employeeSubsidiary.$employee.get(on: req.db)
        let refreshToken: RefreshToken
        if let refreshTokenFound = try await RefreshToken.getRefreshScopedToken(employeeCic: employee.employeeCic, subsidiaryCic: subsidiary.subsidiaryCic, on: req.db)  {
            if !refreshTokenFound.isValid() {
                let newRefreshToken = try await TokenService.generateRefreshToken(employeeSubsidiaryId: employee.requireID(), req: req)
                refreshToken = newRefreshToken
            } else {
                refreshToken = refreshTokenFound
            }
        } else {
            let newRefreshToken = try await TokenService.generateRefreshToken(employeeSubsidiaryId: employeeSubsidiary.requireID(), req: req)
            refreshToken = newRefreshToken
        }
        try refreshToken.validate()
        return refreshToken.token
    }
    static func generateRefreshToken(employeeSubsidiaryId: UUID, req: Request) async throws -> RefreshToken {
        let randomBytes = [UInt8].random(count: 32)
        let token = Data(randomBytes).base64EncodedString()
        let expiresAt = Date().addingTimeInterval(60 * 60 * 24 * 30)// 30 días
        let newRefresToken = RefreshToken(
            employeeSubsidiaryId: employeeSubsidiaryId,
            token: token,
            expiresAt: expiresAt,
            revoked: false
        )
        try await newRefresToken.save(on: req.db)
        return newRefresToken
    }
}
