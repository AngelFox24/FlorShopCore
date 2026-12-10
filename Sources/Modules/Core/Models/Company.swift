import Fluent
import Vapor
import FlorShopDTOs

final class Company: Model, @unchecked Sendable {
    static let schema = "companies"
    @ID(key: .id) var id: UUID?
    @Parent(key: "owner_employee_id") var owner: Employee
    @Field(key: "company_cic") var companyCic: String
    @Field(key: "company_name") var name: String
    @Field(key: "ruc") var ruc: String
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}

    init(
        ownerEmployeeId: UUID,
        companyCic: String,
        name: String,
        ruc: String
    ) {
        self.$owner.id = ownerEmployeeId
        self.companyCic = companyCic
        self.name = name
        self.ruc = ruc
    }
}

extension Company {
    func getOwner(on db: any Database) async throws -> Employee {
        try await $owner.get(on: db)
    }

    static func findCompany(companyCic: String, on db: any Database) async throws -> Company? {
        try await query(on: db).filter(\.$companyCic == companyCic).first()
    }
    
    static func getCompany(companyCic: String, employeeCic: String, on db: any Database) async throws -> Company? {
        try await Company.query(on: db)
            .join(Subsidiary.self, on: \Subsidiary.$company.$id == \Company.$id)
            .join(EmployeeSubsidiary.self, on: \EmployeeSubsidiary.$subsidiary.$id == \Subsidiary.$id)
            .join(Employee.self, on: \Employee.$id == \EmployeeSubsidiary.$employee.$id)
            .filter(Company.self, \.$companyCic == companyCic)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .with(\.$owner)
            .first()
    }

    static func companyNameExist(name: String, on db: any Database) async throws -> Bool {
        try await query(on: db).filter(\.$name == name).first() != nil
    }

    static func companiesOwnedBy(employeeCic: String, on db: any Database) async throws -> [Company] {
        try await query(on: db)
            .join(Employee.self, on: \Employee.$id == \Company.$owner.$id)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .with(\.$owner)
            .all()
    }
    
    static func validateCompanyNotExist(name: String, on db: any Database) async throws {
        // Verificar si existe una compañía con el mismo nombre o subdominio
        let existingCompany = try await Company.query(on: db)
            .group(.or) { group in
                group.filter(\.$name == name)
            }
            .first()
        
        if let company = existingCompany {
            if company.name == name {
                throw Abort(.conflict, reason: "A company with the name '\(name)' already exists.")
            }
        }
    }
    
    static func listEmployeeWorkCompanies(employeeCic: String, on db: any Database) async throws -> [Company] {
        try await Company.query(on: db)
            .join(Subsidiary.self, on: \Subsidiary.$company.$id == \Company.$id)
            .join(EmployeeSubsidiary.self, on: \EmployeeSubsidiary.$subsidiary.$id == \Subsidiary.$id)
            .join(Employee.self, on: \Employee.$id == \EmployeeSubsidiary.$employee.$id)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .filter(EmployeeSubsidiary.self, \.$isActive == true)
            .with(\.$owner)
//            .with(\.$subsidiaries) { subsidiary in
//                subsidiary.with(\.$userSubsidiaries)
//            }
            .all()
    }
    
    static func listEmployeeInvitedCompanies(employeeCic: String, on db: any Database) async throws -> [Company] {
        try await Company.query(on: db)
            .join(Subsidiary.self, on: \Subsidiary.$company.$id == \Company.$id)
            .join(Invitation.self, on: \Invitation.$subsidiary.$id == \Subsidiary.$id)
            .join(Employee.self, on: \Employee.$id == \Invitation.$invitedEmployee.$id)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .filter(Invitation.self, \.$status == .pending)
            .filter(Invitation.self, \.$expiredAt >= Date())
            .with(\.$owner)
//            .with(\.$subsidiaries) { subsidiary in
//                subsidiary.with(\.$invitations) { invitation in
//                    invitation.with(\.$invitedUser)
//                }
//            }
            .all()
    }
}

extension Company {
    func toDTO(employeeCic: String, on db: any Database) async throws -> CompanyResponseDTO {
        let subscription: Subscription? = try await Subscription.query(on: db)
            .join(Company.self, on: \Subscription.$company.$id == \Company.$id)
            .filter(Company.self, \.$companyCic == companyCic)
            .filter(Subscription.self, \.$status == .active)
            .with(\.$plan)
            .first()
        try await self.$owner.load(on: db)
        return CompanyResponseDTO(
            company_cic: self.companyCic,
            name: self.name,
            is_company_owner: self.owner.employeeCic == employeeCic,
            suscription: subscription?.toClientDTO()
        )
    }
    func toClientDTO() -> CompanyClientDTO {
        CompanyClientDTO(
            companyCic: companyCic,
            name: name,
            ruc: ruc,
            createdAt: createdAt ?? Date(),
            updatedAt: updatedAt ?? Date()
        )
    }
}
