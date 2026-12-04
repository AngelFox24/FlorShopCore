import Fluent

struct CreateCustomer: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Customer.schema)
            .id()
            .field("customer_cic", .string, .required)
            .field("is_active", .bool, .required, .sql(.default(true)))
            .field("name", .string, .required)
            .field("last_name", .string)
            .field("total_debt", .int64, .required, .sql(.default(0)))
            .field("credit_score", .int32, .required, .sql(.default(0)))
            .field("credit_days", .int32, .required, .sql(.default(0)))
            .field("date_limit", .date, .required)
            .field("last_date_purchase", .date, .required)
            .field("first_date_purchase_with_credit", .date)
            .field("phone_number", .string)
            .field("credit_limit", .int64, .required, .sql(.default(0)))
            .field("is_credit_limit_active", .bool, .required, .sql(.default(false)))
            .field("is_credit_limit", .bool, .required, .sql(.default(false)))
            .field("is_date_limit_active", .bool, .required, .sql(.default(false)))
            .field("is_date_limit", .bool, .required, .sql(.default(false)))
            .field("image_url", .string)
            .field("company_id", .uuid, .required, .references(Company.schema, "id", onDelete: .cascade))
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "customer_cic")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(Customer.schema).delete()
    }
}