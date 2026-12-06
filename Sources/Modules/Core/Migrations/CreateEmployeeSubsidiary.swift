import Fluent

struct CreateEmployeeSubsidiary: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(EmployeeSubsidiary.schema)
            .id()
            .field("employee_id", .uuid, .required, .references(Employee.schema, "id", onDelete: .cascade))
            .field("subsidiary_id", .uuid, .required, .references(Subsidiary.schema, "id", onDelete: .cascade))
            .field("role_id", .uuid, .required)
            .field("is_active", .bool, .required, .sql(.default(true)))
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "employee_id", "subsidiary_id")
            .foreignKey(["role_id", "subsidiary_id"], references: Role.schema, ["id", "subsidiary_id"], onDelete: .restrict)
            .create()
    }
    func revert(on database: any Database) async throws {
        try await database.schema(EmployeeSubsidiary.schema).delete()
    }
}
