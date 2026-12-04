import Fluent

struct CreateSuscription: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Subscription.schema)
            .id()
            .field("subscription_cic", .string, .required)
            .field("company_id", .uuid, .required, .references(Company.schema, "id", onDelete: .restrict))
            .field("plan_id", .uuid, .required, .references(Plan.schema, "id", onDelete: .restrict))
            .field("status", .string, .required)
            .field("start_at", .datetime, .required)
            .field("end_at", .datetime, .required)
            .field("cancel_at_period_end", .bool, .required, .sql(.default(false)))
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "subscription_cic")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(Subscription.schema).delete()
    }
}
