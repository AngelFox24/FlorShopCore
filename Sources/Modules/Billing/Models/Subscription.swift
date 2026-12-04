import Fluent
import Foundation
import FlorShopDTOs

final class Subscription: Model, @unchecked Sendable {
    static let schema = "subscriptions"
    @ID(key: .id) var id: UUID?
    @Field(key: "subscription_cic") var subscriptionCic: String
    @Parent(key: "company_id") var company: Company
    @Parent(key: "plan_id") var plan: Plan
    @Field(key: "status") var status: SubscriptionStatus
    @Field(key: "start_at") var startAt: Date
    @Field(key: "end_at") var endAt: Date
    @Field(key: "cancel_at_period_end") var cancelAtPeriodEnd: Bool
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}

    init(
        subscriptionCic: String,
        companyId: UUID,
        planId: UUID,
        status: SubscriptionStatus,
        startAt: Date,
        endAt: Date,
        cancelAtPeriodEnd: Bool = false
    ) {
        self.subscriptionCic = subscriptionCic
        self.$company.id = companyId
        self.$plan.id = planId
        self.status = status
        self.startAt = startAt
        self.endAt = endAt
        self.cancelAtPeriodEnd = cancelAtPeriodEnd
    }
}

extension Subscription {
    func toDTO() -> SuscriptionServerDTO {
        SuscriptionServerDTO(
            suscriptionCic: self.subscriptionCic,
            companyCic: self.company.companyCic,
            suscriptionExpireAt: self.endAt,
            planCic: self.plan.planCic,
            status: self.status
        )
    }
    func toClientDTO() -> SuscriptionClientDTO {
        SuscriptionClientDTO(
            suscriptionCic: self.subscriptionCic,
            suscriptionExpireAt: self.endAt,
            planName: self.plan.name,//
            planPrice: Money(self.plan.price)
        )
    }
}


extension Subscription {
    static func firstCurrent(companyCic: String, on db: any Database) async throws -> Subscription? {
        try await query(on: db)
            .join(Company.self, on: \Company.$id == \Subscription.$company.$id)
            .filter(Company.self, \.$companyCic == companyCic)
            .filter(\.$status == .active)
            .filter(\.$startAt <= Date())
            .filter(\.$endAt >= Date())
            .with(\.$plan)
            .first()
    }

    static func getFounderSubscription(employeeCompanies: [CompanyResponseDTO], on db: any Database) async throws -> Subscription? {
        let companiesCic: [String] = employeeCompanies.map { $0.company_cic }
        guard !companiesCic.isEmpty else { return nil }
        return try await Subscription.query(on: db)
            .join(Plan.self, on: \Plan.$id == \Subscription.$plan.$id)
            .join(Company.self, on: \Company.$id == \Subscription.$company.$id)
            .filter(Company.self, \.$companyCic ~~ companiesCic)//companyCic esta en companiesCic
            .filter(Subscription.self, \.$status == .active)
            .filter(Plan.self, \.$price == 0)
            .filter(Subscription.self, \.$startAt <= Date())
            .filter(Subscription.self, \.$endAt >= Date())
            .first()
        
    }
    static func userHasFounderElsewhere(excluding companyCic: String,
                                        companies: [CompanyResponseDTO],
                                        on db: any Database) async throws -> Bool {
        let otherCics = companies.map(\.company_cic).filter { $0 != companyCic }
        guard !otherCics.isEmpty else { return false }
        
        let existing = try await Subscription.query(on: db)
            .join(Plan.self, on: \Plan.$id == \Subscription.$plan.$id)
            .join(Company.self, on: \Company.$id == \Subscription.$company.$id)
            .filter(Company.self, \.$companyCic ~~ otherCics)
            .filter(Subscription.self, \.$status == .active)
            .filter(Plan.self, \.$price == 0)
            .filter(Subscription.self, \.$startAt <= Date())
            .filter(Subscription.self, \.$endAt >= Date())
            .first()
        return existing != nil
    }
}
