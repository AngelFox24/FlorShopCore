import Fluent
import Foundation

final class ProductSubsidiary: Model, @unchecked Sendable {
    static let schema = "product_subsidiaries"
    @ID(key: .id) var id: UUID?
    @Parent(key: "product_id") var product: Product
    @Parent(key: "subsidiary_id") var subsidiary: Subsidiary
    @Field(key: "is_active") var isActive: Bool
    @Field(key: "expiration_date") var expirationDate: Date?
    @Field(key: "quantity_stock") var quantityStock: Int
    @Field(key: "unit_cost") var unitCost: Int
    @Field(key: "unit_price") var unitPrice: Int
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    
    init() {}
    
    init(
        productId: UUID,
        subsidiaryId: UUID,
        isActive: Bool,
        expirationDate: Date? = nil,
        quantityStock: Int,
        unitCost: Int,
        unitPrice: Int
    ) {
        self.$product.id = productId
        self.$subsidiary.id = subsidiaryId
        self.isActive = isActive
        self.expirationDate = expirationDate
        self.quantityStock = quantityStock
        self.unitCost = unitCost
        self.unitPrice = unitPrice
    }
}

extension ProductSubsidiary {
    static func findProductSubsidiary(productCic: String, subsidiaryCic: String, on db: any Database) async throws -> ProductSubsidiary? {
        try await query(on: db)
            .join(Product.self, on: \Product.$id == \ProductSubsidiary.$product.$id)
            .join(Subsidiary.self, on: \Subsidiary.$id == \ProductSubsidiary.$subsidiary.$id)
            .filter(Product.self, \.$productCic == productCic)
            .filter(Subsidiary.self, \.$subsidiaryCic == subsidiaryCic)
            .with(\.$product)
            .first()
    }
    static func activeProductCount(companyCic: String, on db: any Database) async throws -> Int {
        try await query(on: db)
            .join(Product.self, on: \Product.$id == \ProductSubsidiary.$product.$id)
            .join(Company.self, on: \Company.$id == \Product.$company.$id)
            .filter(Company.self, \.$companyCic == companyCic)
            .count()
    }
}
