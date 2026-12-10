import Fluent
import Foundation
import FlorShopDTOs

final class Role: Model, @unchecked Sendable {
    static let schema = "roles"
    @ID(key: .id) var id: UUID?
    @Parent(key: "subsidiary_id") var subsidiary: Subsidiary
    @Field(key: "role_cic") var roleCic: String
    @Field(key: "role_name") var roleName: String
    @Field(key: "is_system_role") var isSystemRole: Bool
    @Field(key: "is_active") var isActive: Bool
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    
    init() {}
    
    init(
        subsidiaryId: UUID,
        roleCic: String,
        roleName: String,
        isActive: Bool = true,
        isSystemRole: Bool = false
    ) {
        self.$subsidiary.id = subsidiaryId
        self.roleCic = roleCic
        self.roleName = roleName
        self.isSystemRole = isSystemRole
        self.isActive = isActive
    }
}

extension Role {
    func toDTO(permissions: [PermissionClientDTO]) -> RoleClientDTO {
        RoleClientDTO(
            roleCic: roleCic,
            roleName: roleName,
            isSystemRole: isSystemRole,
            isActive: isActive,
            permissions: permissions
        )
    }
}

extension Role {
    static func find(roleCic: String, on db: any Database) async throws -> Role? {
        try await query(on: db).filter(\.$roleCic == roleCic).first()
    }

    static func list(subsidiaryCic: String, on db: any Database) async throws -> [Role] {
        try await query(on: db)
            .join(Subsidiary.self, on: \Role.$subsidiary.$id == \Subsidiary.$id)
            .filter(Subsidiary.self, \.$subsidiaryCic == subsidiaryCic)
            .sort(\.$roleName)
            .all()
    }
}
