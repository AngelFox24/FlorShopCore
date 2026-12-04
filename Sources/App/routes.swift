import Fluent
import Vapor

func routes(_ app: Application) async throws {
    let authProviderManager = AuthProviderManager(providers: [GoogleAuthProvider()])
    let employeeManipulation = EmployeeManipulation()
    let companyManipulation = CompanyManipulation()

    try app.register(collection: InvitationController(
        authProviderManager: authProviderManager,
        employeeManipulation: employeeManipulation
    ))
    try app.register(collection: AuthController(
        authProviderManager: authProviderManager,
        employeeManipulation: employeeManipulation
    ))
    try app.register(collection: AuthorizationController())
    try app.register(collection: RoleController())
    try app.register(collection: AuthCompanyController(
        authProviderManager: authProviderManager,
        employeeManipulation: employeeManipulation,
        companyManipulation: companyManipulation
    ))
    try app.register(collection: AuthSubsidiaryController(
        authProviderManager: authProviderManager,
        employeeManipulation: employeeManipulation,
        companyManipulation: companyManipulation
    ))

    let scopedRoutes = app
        .grouped(ScopedTokenMiddleware())
        .grouped(AuthorizationContextMiddleware { request, payload in
            try await AuthorizationController.authorizationContext(
                employeeCic: payload.sub.value,
                subsidiaryCic: payload.subsidiaryCic,
                on: request.db
            )
        })

    try scopedRoutes.register(collection: CompanyController())
    try scopedRoutes.register(collection: SubsidiaryController())
    try scopedRoutes.register(collection: ProductController())
    try scopedRoutes.register(collection: CustomerContoller())
    try scopedRoutes.register(collection: EmployeeController())
    try scopedRoutes.register(collection: SaleController())

    let billingAuthProvider = BillingAuthProvider()
    let culqiProvider = CulqiProvider()
    try app.register(collection: PlanController(authProvider: billingAuthProvider))
    try app.register(collection: OrderController(
        authProvider: billingAuthProvider,
        culqiProvider: culqiProvider
    ))
    try app.register(collection: ChargeController(culqiProvider: culqiProvider))

    try app.register(collection: PlatformAppConfigController())
}
