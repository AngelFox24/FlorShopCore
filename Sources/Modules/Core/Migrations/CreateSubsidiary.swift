import Fluent

struct CreateSubsidiary: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Subsidiary.schema).id()
            .field("company_id", .uuid, .required, .references(Company.schema, "id", onDelete: .cascade))
            .field("subsidiary_cic", .string, .required)
            .field("name", .string, .required)
            .field("is_active", .bool, .required, .sql(.default(true)))
            .field("image_url", .string)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "subsidiary_cic")
            .create()
    }
    func revert(on database: any Database) async throws {
        try await database.schema(Subsidiary.schema).delete()
    }
}