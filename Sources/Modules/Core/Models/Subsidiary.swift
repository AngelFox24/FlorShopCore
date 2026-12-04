import Fluent
import Foundation
import FlorShopDTOs

final class Subsidiary: Model, @unchecked Sendable {
    static let schema = "subsidiaries"
    @ID(key: .id) var id: UUID?
    @Parent(key: "company_id") var company: Company
    @Field(key: "subsidiary_cic") var subsidiaryCic: String
    @Field(key: "name") var name: String
    @Field(key: "is_active") var isActive: Bool
    @Field(key: "image_url") var imageUrl: String?
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    @Children(for: \.$subsidiary) var employees: [EmployeeSubsidiary]
    @Children(for: \.$subsidiary) var invitations: [Invitation]
    
    init() {}
    
    init(
        companyId: UUID,
        subsidiaryCic: String,
        name: String,
        isActive: Bool,
        imageUrl: String?
    ) {
        self.$company.id = companyId
        self.subsidiaryCic = subsidiaryCic
        self.name = name
        self.isActive = isActive
        self.imageUrl = imageUrl
    }
}

extension Subsidiary {
    func getCompanyOwner(on db: any Database) async throws -> Employee {
        let company = try await self.$company.get(on: db)
        return try await company.$owner.get(on: db)
    }
    static func activeCount(companyCic: String, on db: any Database) async throws -> Int {
        try await Subsidiary.query(on: db)
            .join(Company.self, on: \Company.$id == \Subsidiary.$company.$id)
            .filter(Company.self, \.$companyCic == companyCic)
            .count()
    }

    static func findSubsidiary(subsidiaryCic: String, on db: any Database) async throws -> Subsidiary? {
        try await query(on: db).filter(\.$subsidiaryCic == subsidiaryCic).first()
    }

    static func subsidiaryNameExist(name: String, on db: any Database) async throws -> Bool {
        try await query(on: db).filter(\.$name == name).first() != nil
    }

    static func subsidiaryExist(name: String, companyId: UUID, on db: any Database) async throws -> Bool {
        try await query(on: db)
            .filter(\.$company.$id == companyId)
            .filter(\.$name == name)
            .first() != nil
    }
    
    static func listEmployeeWorkSubsidiaries(employeeCic: String, companyCic: String, on db: any Database) async throws -> [Subsidiary] {
        try await Subsidiary.query(on: db)
            .join(Company.self, on: \Subsidiary.$company.$id == \Company.$id)
            .join(EmployeeSubsidiary.self, on: \EmployeeSubsidiary.$subsidiary.$id == \Subsidiary.$id)
            .join(Employee.self, on: \Employee.$id == \EmployeeSubsidiary.$employee.$id)
            .filter(Company.self, \.$companyCic == companyCic)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .filter(EmployeeSubsidiary.self, \.$isActive == true)
            .with(\.$employees)
            .all()
    }
    
    static func listEmployeeInvitedSubsidiaries(employeeCic: String, companyCic: String, on db: any Database) async throws -> [Subsidiary] {
        try await Subsidiary.query(on: db)
            .join(Company.self, on: \Subsidiary.$company.$id == \Company.$id)
            .join(Invitation.self, on: \Invitation.$subsidiary.$id == \Subsidiary.$id)
            .join(Employee.self, on: \Employee.$id == \Invitation.$invitedEmployee.$id)
            .filter(Company.self, \.$companyCic == companyCic)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .filter(Invitation.self, \.$status == .pending)
            .filter(Invitation.self, \.$expiredAt >= Date())
            .with(\.$employees)
            .all()
    }
}

extension Subsidiary {
    func toClientDTO() -> SubsidiaryClientDTO {
        SubsidiaryClientDTO(
            subsidiaryCic: self.subsidiaryCic,
            name: self.name,
            companyCic: self.company.companyCic,
            imageUrl: nil,
            isActive: self.isActive,
            createdAt: self.createdAt ?? Date(),
            updatedAt: self.updatedAt ?? Date()
        )
    }
}
