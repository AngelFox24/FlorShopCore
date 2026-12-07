import Fluent
import Foundation

final class Customer: Model, @unchecked Sendable {
    static let schema = "customers"
    @ID(key: .id) var id: UUID?
    @Field(key: "customer_cic") var customerCic: String
    @Field(key: "is_active") var isActive: Bool
    @Field(key: "name") var name: String
    @Field(key: "last_name") var lastName: String?
    @Field(key: "total_debt") var totalDebt: Int
    @Field(key: "credit_score") var creditScore: Int
    @Field(key: "credit_days") var creditDays: Int
    @Field(key: "date_limit") var dateLimit: Date
    @Field(key: "last_date_purchase") var lastDatePurchase: Date
    @Field(key: "first_date_purchase_with_credit") var firstDatePurchaseWithCredit: Date?
    @Field(key: "phone_number") var phoneNumber: String?
    @Field(key: "credit_limit") var creditLimit: Int
    @Field(key: "is_credit_limit_active") var isCreditLimitActive: Bool
    @Field(key: "is_credit_limit") var isCreditLimit: Bool
    @Field(key: "is_date_limit_active") var isDateLimitActive: Bool
    @Field(key: "is_date_limit") var isDateLimit: Bool
    @Field(key: "image_url") var imageUrl: String?
    @Parent(key: "company_id") var company: Company
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    
    init() {}
    
    init(
        customerCic: String,
        isActive: Bool,
        name: String,
        lastName: String?,
        totalDebt: Int,
        creditScore: Int,
        creditDays: Int,
        isCreditLimitActive: Bool,
        isCreditLimit: Bool,
        isDateLimitActive: Bool,
        isDateLimit: Bool,
        dateLimit: Date,
        firstDatePurchaseWithCredit: Date?,
        lastDatePurchase: Date,
        phoneNumber: String?,
        creditLimit: Int,
        imageUrl: String?,
        companyCic: String,
        companyId: UUID
    ) {
        self.customerCic = customerCic
        self.isActive = isActive
        self.name = name
        self.lastName = lastName
        self.totalDebt = totalDebt
        self.creditScore = creditScore
        self.creditDays = creditDays
        self.isCreditLimitActive = isCreditLimitActive
        self.isCreditLimit = isCreditLimit
        self.isDateLimitActive = isDateLimitActive
        self.isDateLimit = isDateLimit
        self.dateLimit = dateLimit
        self.firstDatePurchaseWithCredit = firstDatePurchaseWithCredit
        self.lastDatePurchase = lastDatePurchase
        self.phoneNumber = phoneNumber
        self.creditLimit = creditLimit
        self.imageUrl = imageUrl
        self.$company.id = companyId
    }
}

extension Customer {
    static func findCustomer(customerCic: String, on db: any Database) async throws -> Customer? {
        try await query(on: db).filter(\.$customerCic == customerCic).first()
    }

    static func activeCount(companyCic: String, on db: any Database) async throws -> Int {
        try await query(on: db)
            .join(Company.self, on: \Company.$id == \Customer.$company.$id)
            .filter(Company.self, \.$companyCic == companyCic)
            .filter(\.$isActive == true)
            .count()
    }
}
