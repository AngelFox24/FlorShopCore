import Fluent

struct CreateSaleDetail: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(SaleDetail.schema)
            .id()
            .field("sale_id", .uuid, .required, .references(Sale.schema, "id", onDelete: .cascade))
            .field("product_name", .string, .required)
            .field("bar_code", .string, .required)
            .field("quantity_sold", .int32, .required)
            .field("subtotal", .int64, .required)
            .field("unit_type", .string, .required)
            .field("unit_cost", .int64, .required)
            .field("unit_price", .int64, .required)
            .field("image_url", .string)
            .field("subsidiary_cic", .string, .required)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .create()
    }

    func revert(on database: any Database) async throws {
        try await database.schema(SaleDetail.schema).delete()
    }
}