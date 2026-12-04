import Fluent
import Foundation
import FlorShopDTOs

final class Sale: Model, @unchecked Sendable {
    static let schema = "sales"
    @ID(key: .id) var id: UUID?
    @Field(key: "payment_type") var paymentType: PaymentType
    @Field(key: "sale_date") var saleDate: Date
    @Field(key: "total") var total: Int
    @Field(key: "total_charged") var totalCharged: Int
    @Field(key: "rounding_difference") var roundingDifference: Int
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    @Parent(key: "employee_subsidiary_id") var employeeSubsidiary: EmployeeSubsidiary
    @OptionalParent(key: "customer_id") var customer: Customer?
    @Children(for: \.$sale) var details: [SaleDetail]

    init() {}

    init(
        paymentType: PaymentType,
        saleDate: Date,
        total: Int,
        totalCharged: Int,
        roundingDifference: Int,
        employeeSubsidiaryId: UUID,
        customerId: UUID?
    ) {
        self.paymentType = paymentType
        self.saleDate = saleDate
        self.total = total
        self.totalCharged = totalCharged
        self.roundingDifference = roundingDifference
        self.$employeeSubsidiary.id = employeeSubsidiaryId
        self.$customer.id = customerId
    }
}
