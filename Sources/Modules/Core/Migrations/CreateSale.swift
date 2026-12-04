import Fluent

struct CreateSale: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Sale.schema)
            .id()
            .field("payment_type", .string, .required)
            .field("sale_date", .date, .required)
            .field("total", .int64, .required)
            .field("total_charged", .int64, .required)
            .field("rounding_difference", .int64, .required, .sql(.default(0)))
            .field("employee_subsidiary_id", .uuid, .required, .references(EmployeeSubsidiary.schema, "id", onDelete: .restrict))
            .field("customer_id", .uuid, .references(Customer.schema, "id", onDelete: .setNull))
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(Sale.schema).delete()
    }
}