import Fluent

struct CreatePayment: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Payment.schema)
            .id()
            .field("payment_cic", .string, .required)
            .field("subscription_id", .uuid, .references(Subscription.schema, "id", onDelete: .setNull))
            .field("plan_id", .uuid, .required, .references(Plan.schema, "id", onDelete: .restrict))
            .field("company_id", .uuid, .required, .references(Company.schema, "id", onDelete: .restrict))
            .field("payer_employee_id", .uuid, .required, .references(Employee.schema, "id", onDelete: .restrict))
            .field("amount", .int64, .required)
            .field("currency", .string, .required)
            .field("status", .string, .required)
            .field("order_status", .string, .required)
            .field("charge_status", .string, .required, .sql(.default("'notGenerated'")))
            .field("culqi_order", .string, .required)
            .field("culqi_charge", .string)
            .field("prorated", .bool, .required, .sql(.default(false)))
            .field("paid_at", .datetime)
            .field("refunded_at", .datetime)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "payment_cic")
            .unique(on: "culqi_order")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(Payment.schema).delete()
    }
}