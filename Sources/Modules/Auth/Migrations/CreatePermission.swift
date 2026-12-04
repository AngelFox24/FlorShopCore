import Fluent

struct CreatePermission: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Permission.schema).id()
            .field("permission_cic", .string, .required)
            .field("name", .string, .required)
            .field("key", .string, .required)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "permission_cic")
            .unique(on: "key")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(Permission.schema).delete()
    }
}