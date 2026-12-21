import Fluent
import Foundation
import FlorShopDTOs

final class Invitation: Model, @unchecked Sendable {
    static let schema = "invitations"
    @ID(key: .id) var id: UUID?
    @Parent(key: "invited_by_employee_id") var invitedByEmployee: Employee
    @OptionalParent(key: "invited_employee_id") var invitedEmployee: Employee?
    @Parent(key: "subsidiary_id") var subsidiary: Subsidiary
    @Parent(key: "role_id") var role: Role
    @Field(key: "invitation_cic") var invitationCic: String
    @Field(key: "email") var email: String
    @Field(key: "status") var status: InvitationStatus
    @Field(key: "expired_at") var expiredAt: Date
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}

    init(
        invitedByEmployeeId: UUID,
        invitedEmployeeId: UUID?,
        subsidiaryId: UUID,
        roleId: UUID,
        invitationCic: String,
        email: String,
        status: InvitationStatus,
        expiredAt: Date
    ) {
        self.$invitedByEmployee.id = invitedByEmployeeId
        self.$invitedEmployee.id = invitedEmployeeId
        self.$subsidiary.id = subsidiaryId
        self.$role.id = roleId
        self.invitationCic = invitationCic
        self.email = email
        self.status = status
        self.expiredAt = expiredAt
    }
}

extension Invitation {
    func toDTO() -> InvitationClientDTO {
        InvitationClientDTO(
            invitationCic: invitationCic,
            email: email,
            invitedByEmployee: invitedByEmployee.toEmployeeDTO(),
            subsidiary: subsidiary.toSubsidiaryDTO(),
            role: role.toDTO(permissions: []),
            expiredAt: expiredAt
        )
    }
}

extension Array where Element == Invitation {
    func mapToListDTO() -> [InvitationClientDTO] {
        return self.compactMap({$0.toDTO()})
    }
}

extension Invitation {
    static func findPendingInvitations(employeeCic: String, emails: [String], on db: any Database) async throws -> [Invitation] {
        let invitations = try await query(on: db)
            .filter(\.$email ~~ emails)
            .filter(\.$status == .pending)
            .filter(\.$expiredAt >= Date())
            .with(\.$invitedEmployee)
            .with(\.$invitedByEmployee)
            .all()
        return invitations.filter { invitation in
            invitation.invitedEmployee == nil || invitation.invitedEmployee?.employeeCic == employeeCic
        }
    }
    static func findSubsidiaryPendingInvitations(subsidiaryCic: String, on db: any Database) async throws -> [Invitation] {
        try await query(on: db)
            .join(Subsidiary.self, on: \Subsidiary.$id == \Invitation.$subsidiary.$id)
            .filter(Subsidiary.self, \.$subsidiaryCic == subsidiaryCic)
            .filter(\.$status == .pending)
            .filter(\.$expiredAt >= Date())
            .with(\.$invitedByEmployee)
            .all()
    }

    static func pendingForEmployee(employeeCic: String, on db: any Database) async throws -> [Invitation] {
        try await query(on: db)
            .join(Employee.self, on: \Employee.$id == \Invitation.$invitedEmployee.$id)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .filter(\.$status == .pending)
            .filter(\.$expiredAt >= Date())
            .all()
    }

    static func pendingEmployeeCount(companyCic: String, on db: any Database) async throws -> Int {
        try await query(on: db)
            .join(Subsidiary.self, on: \Subsidiary.$id == \Invitation.$subsidiary.$id)
            .join(Company.self, on: \Company.$id == \Subsidiary.$company.$id)
            .filter(Company.self, \.$companyCic == companyCic)
            .filter(Invitation.self, \.$status == .pending)
            .filter(\.$expiredAt >= Date())
            .count()
    }
    
    static func findPendingInvitationsInSubsidiary(employeeCic: String, subsidiaryCic: String, on db: any Database) async throws -> Invitation? {
        try await Invitation.query(on: db)
            .join(Subsidiary.self, on: \Subsidiary.$id == \Invitation.$subsidiary.$id)
            .join(Employee.self, on: \Invitation.$invitedEmployee.$id == \Employee.$id)
            .filter(Invitation.self, \.$status == .pending)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .filter(Subsidiary.self, \.$subsidiaryCic == subsidiaryCic)
            .with(\.$invitedEmployee)
            .with(\.$subsidiary)
            .first()
    }
}
