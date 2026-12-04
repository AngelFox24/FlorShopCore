import Fluent
import Foundation
import FlorShopDTOs

final class Employee: Model, @unchecked Sendable {
    static let schema = "employees"
    @ID(key: .id) var id: UUID?
    @Field(key: "employee_cic") var employeeCic: String
    @Field(key: "name") var name: String
    @Field(key: "last_name") var lastName: String
    @Field(key: "phone_number") var phoneNumber: String?
    @Field(key: "image_url") var imageUrl: String?
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    @Children(for: \.$employee) var identities: [EmployeeIdentity]
    
    init() {}
    
    init(
        employeeCic: String,
        name: String,
        lastName: String,
        phoneNumber: String?,
        imageUrl: String?
    ) {
        self.employeeCic = employeeCic
        self.name = name
        self.lastName = lastName
        self.phoneNumber = phoneNumber
        self.imageUrl = imageUrl
    }
}

extension Employee{
    static func findEmployee(employeeCic: String, on db: any Database) async throws -> Employee? {
        try await query(on: db).filter(\.$employeeCic == employeeCic).first()
    }

    static func findEmployee(email: String, on db: any Database) async throws -> Employee? {
        try await query(on: db)
            .join(EmployeeIdentity.self, on: \EmployeeIdentity.$employee.$id == \Employee.$id)
            .filter(EmployeeIdentity.self, \.$email == email)
            .first()
    }

    static func findEmployee(email: String, provider: AuthProvider, on db: any Database) async throws -> Employee? {
        try await query(on: db)
            .join(EmployeeIdentity.self, on: \EmployeeIdentity.$employee.$id == \Employee.$id)
            .filter(EmployeeIdentity.self, \.$email == email)
            .filter(EmployeeIdentity.self, \.$provider == provider)
            .first()
    }

    static func findEmployee(employeeCic: String, subsidiaryCic: String, on db: any Database) async throws -> Employee? {
        try await query(on: db)
            .join(EmployeeSubsidiary.self, on: \EmployeeSubsidiary.$employee.$id == \Employee.$id)
            .join(Subsidiary.self, on: \Subsidiary.$id == \EmployeeSubsidiary.$subsidiary.$id)
            .filter(\.$employeeCic == employeeCic)
            .filter(Subsidiary.self, \.$subsidiaryCic == subsidiaryCic)
            .first()
    }
}
