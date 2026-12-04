import Fluent

struct CreateEmployeeIdentity: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(EmployeeIdentity.schema).id()
            .field("employee_id", .uuid, .required, .references(Employee.schema, "id", onDelete: .cascade))
            .field("provider", .string, .required)
            .field("provider_id", .string, .required)
            .field("email", .string, .required)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "provider", "provider_id")
            .create()
    }
    func revert(on database: any Database) async throws {
        try await database.schema(EmployeeIdentity.schema).delete()
    }
}
