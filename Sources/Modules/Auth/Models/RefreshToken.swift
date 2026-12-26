import Fluent
import Foundation
import Vapor

final class RefreshToken: Model, @unchecked Sendable {
    static let schema = "refresh_tokens"
    @ID(key: .id) var id: UUID?
    @Parent(key: "employee_subsidiary_id") var employeeSubsidiary: EmployeeSubsidiary
    @Field(key: "token") var token: String
    @Field(key: "expires_at") var expiresAt: Date
    @Field(key: "revoked") var revoked: Bool
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    
    init() {}
    
    init(
        employeeSubsidiaryId: UUID,
        token: String,
        expiresAt: Date,
        revoked: Bool
    ) {
        self.$employeeSubsidiary.id = employeeSubsidiaryId
        self.token = token
        self.expiresAt = expiresAt
        self.revoked = revoked
    }
}

extension RefreshToken {
    static func getRefreshScopedToken(employeeCic: String, subsidiaryCic: String, on db: any Database) async throws -> RefreshToken? {
        try await query(on: db)
            .join(EmployeeSubsidiary.self, on: \EmployeeSubsidiary.$id == \RefreshToken.$employeeSubsidiary.$id)
            .join(Employee.self, on: \Employee.$id == \EmployeeSubsidiary.$employee.$id)
            .join(Subsidiary.self, on: \Subsidiary.$id == \EmployeeSubsidiary.$subsidiary.$id)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .filter(Subsidiary.self, \.$subsidiaryCic == subsidiaryCic)
            .first()
    }
    
    static func findRefreshScopedToken(token: String, on db: any Database) async throws -> RefreshToken? {
        try await query(on: db)
            .filter(\.$token == token)
            .join(EmployeeSubsidiary.self, on: \EmployeeSubsidiary.$id == \RefreshToken.$employeeSubsidiary.$id)
            .filter(EmployeeSubsidiary.self, \.$isActive == true)
            .with(\.$employeeSubsidiary)
            .first()
    }
}
    
extension RefreshToken {
    func validate() throws {
        guard !revoked else { throw APIError.auth(.refreshTokenRevoked, message: "Refresh token has been revoked.") }
        guard expiresAt > Date() else { throw APIError.auth(.refreshTokenExpired, message: "Refresh token has expired.") }
    }

    func isValid() -> Bool { !revoked && expiresAt > Date() }
}
