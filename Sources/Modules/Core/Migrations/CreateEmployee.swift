import Fluent

struct CreateEmployee: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Employee.schema).id()
            .field("employee_cic", .string, .required)
            .field("name", .string, .required)
            .field("last_name", .string, .required)
            .field("email", .string, .required)
            .field("phone_number", .string)
            .field("image_url", .string)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "employee_cic")
            .unique(on: "email")
            .create()
    }
    func revert(on database: any Database) async throws {
        try await database.schema(Employee.schema).delete()
    }
}