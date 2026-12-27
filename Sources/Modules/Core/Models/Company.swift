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
    @Field(key: "image_url") var imageUrl: String?
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}

    init(
        ownerEmployeeId: UUID,
        companyCic: String,
        name: String,
        ruc: String,
        imageUrl: String?
    ) {
        self.$owner.id = ownerEmployeeId
        self.companyCic = companyCic
        self.name = name
        self.ruc = ruc
        self.imageUrl = imageUrl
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
                throw APIError.business(.companyNameAlreadyExists, message: "A company with the name '\(name)' already exists.")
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
            .all()
    }
    
    static func employeeHasBilling(companyCic: String, employeeCic: String, on db: any Database) async throws -> Bool {
        // 1) Owner de ESTA compañía
        let isOwner = try await Company.query(on: db)
            .join(Employee.self, on: \Employee.$id == \Company.$owner.$id)
            .filter(\.$companyCic == companyCic)          // <-- faltaba
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .first() != nil

        if isOwner { return true }

        // 2) Miembro activo con permiso manageBilling
        return try await EmployeeSubsidiary.query(on: db)
            .join(Subsidiary.self, on: \Subsidiary.$id == \EmployeeSubsidiary.$subsidiary.$id)
            .join(Employee.self, on: \Employee.$id == \EmployeeSubsidiary.$employee.$id)
            .join(Company.self, on: \Company.$id == \Subsidiary.$company.$id)
            .join(Role.self, on: \Role.$id == \EmployeeSubsidiary.$role.$id)
            .join(RolePermission.self, on: \RolePermission.$role.$id == \Role.$id)
            .join(Permission.self, on: \Permission.$id == \RolePermission.$permission.$id)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .filter(Company.self, \.$companyCic == companyCic)
            .filter(Permission.self, \.$key == .manageBilling)
            .filter(Role.self, \.$isActive == true)
            .filter(EmployeeSubsidiary.self, \.$isActive == true)
            .first() != nil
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
            imageUrl: self.imageUrl,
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
