import Fluent

struct CreateInvitation: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Invitation.schema).id()
            .field("invited_by_employee_id", .uuid, .required, .references(Employee.schema, "id", onDelete: .restrict))
            .field("invited_employee_id", .uuid, .references(Employee.schema, "id", onDelete: .setNull))
            .field("subsidiary_id", .uuid, .required, .references(Subsidiary.schema, "id", onDelete: .cascade))
            .field("role_id", .uuid, .required)
            .field("invitation_cic", .string, .required)
            .field("email", .string, .required)
            .field("status", .string, .required)
            .field("expired_at", .datetime, .required)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "email", "subsidiary_id")
            .foreignKey(["role_id", "subsidiary_id"], references: Role.schema, ["id", "subsidiary_id"], onDelete: .restrict)
            .create()
    }
    func revert(on database: any Database) async throws {
        try await database.schema(Invitation.schema).delete()
    }
}