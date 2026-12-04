import Fluent

struct CreateRolePermission: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(RolePermission.schema)
            .id()
            .field("role_id", .uuid, .required, .references(Role.schema, "id", onDelete: .cascade))
            .field("permission_id", .uuid, .required, .references(Permission.schema, "id", onDelete: .cascade))
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "role_id", "permission_id")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(RolePermission.schema).delete()
    }
}