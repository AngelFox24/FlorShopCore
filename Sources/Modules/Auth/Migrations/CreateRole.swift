import Fluent

struct CreateRole: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Role.schema)
            .id()
            .field("subsidiary_id", .uuid, .required, .references(Subsidiary.schema, "id", onDelete: .cascade))
            .field("role_cic", .string, .required)
            .field("role_name", .string, .required)
            .field("is_system_role", .bool, .required, .sql(.default(false)))
            .field("is_active", .bool, .required, .sql(.default(true)))
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "role_cic")
            .unique(on: "subsidiary_id", "role_name")
            .unique(on: "id", "subsidiary_id")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(Role.schema).delete()
    }
}