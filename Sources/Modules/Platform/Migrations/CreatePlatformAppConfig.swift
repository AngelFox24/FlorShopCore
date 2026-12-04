import Fluent

struct CreatePlatformAppConfig: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(PlatformAppConfig.schema)
            .id()
            .field("platform", .string, .required)
            .field("minimum_version", .string, .required)
            .field("latest_version", .string, .required)
            .field("force_update", .bool, .required, .sql(.default(false)))
            .field("maintenance_mode", .bool, .required, .sql(.default(false)))
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(PlatformAppConfig.schema).delete()
    }
}
