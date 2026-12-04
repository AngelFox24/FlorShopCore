import Fluent
import Foundation

final class RolePermission: Model, @unchecked Sendable {
    static let schema = "role_permissions"
    @ID(key: .id) var id: UUID?
    @Parent(key: "role_id") var role: Role
    @Parent(key: "permission_id") var permission: Permission
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    
    init() {}
    
    init(
        roleId: UUID,
        permissionId: UUID
    ) {
        self.$role.id = roleId
        self.$permission.id = permissionId
    }
}

extension RolePermission {
    static func permissions(roleCic: String, on db: any Database) async throws -> [RolePermission] {
        try await query(on: db)
            .join(Role.self, on: \RolePermission.$role.$id == \Role.$id)
            .filter(Role.self, \.$roleCic == roleCic)
            .with(\.$permission)
            .all()
    }
}
