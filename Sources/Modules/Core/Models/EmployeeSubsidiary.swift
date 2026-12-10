import Fluent
import Foundation

final class EmployeeSubsidiary: Model, @unchecked Sendable {
    static let schema = "employee_subsidiaries"
    @ID(key: .id) var id: UUID?
    @Parent(key: "employee_id") var employee: Employee
    @Parent(key: "subsidiary_id") var subsidiary: Subsidiary
    @Parent(key: "role_id") var role: Role
    @Field(key: "is_active") var isActive: Bool
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    
    init() {}
    
    init(
        employeeId: UUID,
        subsidiaryId: UUID,
        roleId: UUID,
        isActive: Bool
    ) {
        self.$employee.id = employeeId
        self.$subsidiary.id = subsidiaryId
        self.$role.id = roleId
        self.isActive = isActive
    }
}

extension EmployeeSubsidiary {
    static func findWorkedCompanies(employeeCic: String, on db: any Database) async throws -> [Company] {
        try await Company.query(on: db)
            .join(Subsidiary.self, on: \Subsidiary.$company.$id == \Company.$id)
            .join(EmployeeSubsidiary.self, on: \EmployeeSubsidiary.$subsidiary.$id == \Subsidiary.$id)
            .join(Employee.self, on: \Employee.$id == \EmployeeSubsidiary.$employee.$id)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .with(\.$owner)
            .all()
    }
    static func findEmployeeSubsidiary(employeeCic: String, subsidiaryCic: String, on db: any Database) async throws -> EmployeeSubsidiary? {
        try await query(on: db)
            .join(Employee.self, on: \Employee.$id == \EmployeeSubsidiary.$employee.$id)
            .join(Subsidiary.self, on: \Subsidiary.$id == \EmployeeSubsidiary.$subsidiary.$id)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .filter(Subsidiary.self, \.$subsidiaryCic == subsidiaryCic)
            .with(\.$employee)
            .with(\.$subsidiary)
            .with(\.$role)
            .first()
    }

    static func activeCount(companyCic: String, on db: any Database) async throws -> Int {
        try await query(on: db)
            .join(Subsidiary.self, on: \Subsidiary.$id == \EmployeeSubsidiary.$subsidiary.$id)
            .join(Company.self, on: \Company.$id == \Subsidiary.$company.$id)
            .filter(Company.self, \.$companyCic == companyCic)
            .filter(\.$isActive == true)
            .count()
    }
    
    static func getSubsidiaryWhereEmployeeWorks(
        employeeCic: String,
        subsidiaryCic: String,
        on db: any Database
    ) async throws -> EmployeeSubsidiary? {
        return try await EmployeeSubsidiary.query(on: db)
            .join(Employee.self, on: \EmployeeSubsidiary.$employee.$id == \Employee.$id)
            .join(Subsidiary.self, on: \EmployeeSubsidiary.$subsidiary.$id == \Subsidiary.$id)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .filter(Subsidiary.self, \.$subsidiaryCic == subsidiaryCic)
            .with(\.$employee)
            .with(\.$subsidiary)
            .with(\.$role)
            .first()
    }
}
