import Vapor
import Fluent

extension Application {
    func configureMigrations() {
        self.migrations.add(CreateEmployee())
        self.migrations.add(CreateCompany())
        self.migrations.add(CreateSubsidiary())
        self.migrations.add(CreateEmployeeIdentity())
        self.migrations.add(CreatePermission())
        self.migrations.add(CreateRole())
        self.migrations.add(CreateRolePermission())
        self.migrations.add(CreateInvitation())
        self.migrations.add(CreateEmployeeSubsidiary())
        self.migrations.add(CreateRefreshToken())
        self.migrations.add(CreateAuthorizationCode())
        self.migrations.add(CreateInternalService())
        self.migrations.add(CreateCustomer())
        self.migrations.add(CreateProduct())
        self.migrations.add(CreateProductSubsidiary())
        self.migrations.add(CreateSale())
        self.migrations.add(CreateSaleDetail())
        self.migrations.add(CreatePlan())
        self.migrations.add(CreatePlanFeature())
        self.migrations.add(CreateSuscription())
        self.migrations.add(CreatePayment())
        self.migrations.add(CreatePlatformAppConfig())
    }
}
