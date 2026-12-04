import Fluent

struct CreateAuthorizationCode: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(AuthorizationCode.schema)
            .id()
            .field("code", .string, .required)
            .field("exchange_code", .string, .required)
            .field("email", .string, .required)
            .field("provider", .string, .required)
            .field("provider_id", .string, .required)
            .field("name", .string)
            .field("picture", .string)
            .field("expired_at", .datetime, .required)
            .field("exchange_expired_at", .datetime, .required)
            .field("is_exchanged", .bool, .required)
            .field("is_used_for_registration", .bool, .required)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "code")
            .unique(on: "exchange_code")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(AuthorizationCode.schema).delete()
    }
}