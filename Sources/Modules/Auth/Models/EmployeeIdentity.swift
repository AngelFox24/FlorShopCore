import Fluent
import Foundation
import FlorShopDTOs

final class EmployeeIdentity: Model, @unchecked Sendable {
    static let schema = "employee_identities"
    @ID(key: .id) var id: UUID?
    @Parent(key: "employee_id") var employee: Employee
    @Field(key: "provider") var provider: AuthProvider
    @Field(key: "provider_id") var providerId: String
    @Field(key: "email") var email: String
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    
    init() {}
    
    init(
        employeeId: UUID,
        provider: AuthProvider,
        providerId: String,
        email: String
    ) {
        self.$employee.id = employeeId
        self.provider = provider
        self.providerId = providerId
        self.email = email
    }
}

extension EmployeeIdentity {
    static func findEmployeeIdentities(email: String, on db: any Database) async throws -> [EmployeeIdentity] {
        try await query(on: db).filter(\.$email == email).with(\.$employee).all()
    }
    
    static func findFirstEmployeeIdentity(email: String, on db: any Database) async throws -> EmployeeIdentity? {
        try await query(on: db).filter(\.$email == email).with(\.$employee).first()
    }

    static func findEmployeeIdentity(email: String, provider: AuthProvider, on db: any Database) async throws -> EmployeeIdentity? {
        try await query(on: db)
            .filter(\.$email == email)
            .filter(\.$provider == provider)
            .with(\.$employee)
            .first()
    }
    static func findEmployeeIdentityForAddOtherProvider(email: String, provider: AuthProvider, on db: any Database) async throws -> EmployeeIdentity? {
        try await EmployeeIdentity.query(on: db)
            .filter(EmployeeIdentity.self, \.$email == email)
            .filter(EmployeeIdentity.self, \.$provider != provider)
            .with(\.$employee)
            .first()
    }
    static func findEmployeeIdentity(employeeCic: String, on db: any Database) async throws -> EmployeeIdentity? {
        try await query(on: db)
            .join(Employee.self, on: \Employee.$id == \EmployeeIdentity.$employee.$id)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .with(\.$employee)
            .first()
    }
}
