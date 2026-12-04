import Fluent
import Foundation
import FlorShopDTOs

final class Payment: Model, @unchecked Sendable {
    static let schema = "payments"
    @ID(key: .id) var id: UUID?
    @Field(key: "payment_cic") var paymentCic: String
    @OptionalParent(key: "subscription_id") var subscription: Subscription?
    @Parent(key: "plan_id") var plan: Plan
    @Parent(key: "company_id") var company: Company
    @Parent(key: "payer_employee_id") var payerEmployee: Employee
    @Field(key: "amount") var amount: Int
    @Field(key: "currency") var currency: Currency
    @Field(key: "status") var status: PaymentStatus
    @Field(key: "order_status") var orderStatus: OrderPaymentStatus
    @Field(key: "charge_status") var chargeStatus: ChargePaymentStatus
    @Field(key: "culqi_order") var culqiOrder: String
    @Field(key: "culqi_charge") var culqiCharge: String?
    @Field(key: "prorated") var prorated: Bool
    @Field(key: "paid_at") var paidAt: Date?
    @Field(key: "refunded_at") var refundedAt: Date?
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?

    init() {}

    init(
        paymentCic: String,
        subscriptionId: UUID?,
        planId: UUID,
        companyId: UUID,
        payerEmployeeId: UUID,
        amount: Int,
        currency: Currency,
        status: PaymentStatus,
        orderStatus: OrderPaymentStatus,
        chargeStatus: ChargePaymentStatus,
        culqiOrder: String,
        culqiCharge: String?,
        prorated: Bool,
        paidAt: Date? = nil,
        refundedAt: Date? = nil
    ) {
        self.paymentCic = paymentCic
        self.$subscription.id = subscriptionId
        self.$plan.id = planId
        self.$company.id = companyId
        self.$payerEmployee.id = payerEmployeeId
        self.amount = amount
        self.currency = currency
        self.status = status
        self.orderStatus = orderStatus
        self.chargeStatus = chargeStatus
        self.culqiOrder = culqiOrder
        self.culqiCharge = culqiCharge
        self.prorated = prorated
        self.paidAt = paidAt
        self.refundedAt = refundedAt
    }

    static func find(culqiOrder: String, on db: any Database) async throws -> Payment? {
        try await query(on: db)
            .filter(\.$culqiOrder == culqiOrder)
            .with(\.$plan)
            .first()
    }

    static func find(paymentCic: String, on db: any Database) async throws -> Payment? {
        try await query(on: db)
            .filter(\.$paymentCic == paymentCic)
            .with(\.$plan)
            .with(\.$subscription)
            .first()
    }
}
