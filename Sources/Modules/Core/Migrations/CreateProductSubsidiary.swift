import Fluent

struct CreateProductSubsidiary: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(ProductSubsidiary.schema)
            .id()
            .field("product_id", .uuid, .required, .references(Product.schema, "id", onDelete: .cascade))
            .field("subsidiary_id", .uuid, .required, .references(Subsidiary.schema, "id", onDelete: .cascade))
            .field("is_active", .bool, .required, .sql(.default(true)))
            .field("expiration_date", .date)
            .field("quantity_stock", .int32, .required, .sql(.default(0)))
            .field("unit_cost", .int64, .required)
            .field("unit_price", .int64, .required)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "product_id", "subsidiary_id")
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(ProductSubsidiary.schema).delete()
    }
}