import Fluent
import Foundation
import FlorShopDTOs

final class Plan: Model, @unchecked Sendable {
    static let schema = "plans"
    
    @ID(key: .id) var id: UUID?
    @Field(key: "plan_cic") var planCic: String
    @Field(key: "name") var name: String
    @Field(key: "description") var description: String
    @Field(key: "price") var price: Int
    @Field(key: "currency") var currency: Currency
    @Field(key: "interval") var interval: BillingInterval
    @Field(key: "is_active") var isActive: Bool
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    @Children(for: \.$plan) var features: [PlanFeature]
    
    init() {}
    
    init(
        planCic: String,
        name: String,
        description: String,
        price: Int,
        currency: Currency,
        interval: BillingInterval,
        isActive: Bool = true
    ) {
        self.planCic = planCic
        self.name = name
        self.description = description
        self.price = price
        self.currency = currency
        self.interval = interval
        self.isActive = isActive
    }
}

extension Plan {
    func toModel() -> PlanWebClientDTO {
        .init(
            planCic: planCic,
            title: name,
            description: description,
            price: Money(price),
            billingInterval: interval,
            details: features.compactMap { $0.isWebVisible ? $0.label : nil }
        )
    }
    func toDTO() -> PlanDTO {
        PlanDTO(
            planCic: self.planCic,
            name: self.name,
            price: Money(self.price),
            currency: self.currency,
            interval: self.interval,
            isActive: self.isActive,
            limits: self.features.toDTOs()
        )
    }
}

extension Plan {
    static func getAllActivePlans(on db: any Database) async throws -> [PlanWebClientDTO] {
        try await Plan.query(on: db)
            .filter(Plan.self, \.$isActive == true)
            .with(\.$features)
            .all()
            .map { $0.toModel() }
    }
    static func getPlan(planCic: String, on db: any Database) async throws -> Plan? {
        return try await Plan.query(on: db)
            .filter(Plan.self, \.$planCic == planCic)
            .with(\.$features)
            .first()
    }
    static func getActivePlan(planCic: String, on db: any Database) async throws -> Plan? {
        return try await Plan.query(on: db)
            .filter(Plan.self, \.$planCic == planCic)
            .filter(Plan.self, \.$isActive == true)
            .first()
    }
    static func nameExist(name: String, on db: any Database) async throws -> Bool {
        let plan = try await Plan.query(on: db)
            .filter(Plan.self, \.$name == name)
            .first()
        return plan != nil
    }
}
