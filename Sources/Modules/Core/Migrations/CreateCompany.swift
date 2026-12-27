import Fluent

struct CreateCompany: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Company.schema)
            .id()
            .field("owner_employee_id", .uuid, .required, .references(Employee.schema, "id", onDelete: .restrict))
            .field("company_cic", .string, .required)
            .field("company_name", .string, .required)
            .field("ruc", .string, .required)
            .field("image_url", .string)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "company_cic")
            .unique(on: "ruc")
            .create()
    }
    func revert(on database: any Database) async throws {
        try await database.schema(Company.schema).delete()
    }
}
