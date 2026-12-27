import Vapor
import Fluent
import FlorShopDTOs
import FlorShopNetworking

struct AuthCompanyController: RouteCollection {
    let authProviderManager: AuthProviderManager
    let employeeManipulation: EmployeeManipulation
    let companyManipulation: CompanyManipulation
    func boot(routes: any RoutesBuilder) throws {
        let companyWithPlans = routes.grouped("company-with-suscription")
        companyWithPlans.get(use: getCompaniesWithPlan)
        let company = routes.grouped("company")
        company.get(use: getUserCompanies)
        company.post(use: updateCompany)
        let register = company.grouped("register")
        register.post(use: registerCompany)
        let cic = company.grouped("cic")
        cic.get(use: getUserCompany)
    }
    //Usado por la app
    //MARK: GET: /company
    @Sendable
    func getUserCompanies(_ req: Request) async throws -> [CompanyResponseDTO] {
        let payload = try await req.jwt.selfflorshop.verifyBaseToken()
        return try await companyManipulation.getWorkedCompanies(employeeCic: payload.sub.value, db: req.db)
    }
    //Usado por la web
    //MARK: GET: /company-with-suscription
    @Sendable
    func getCompaniesWithPlan(_ req: Request) async throws -> [CompanyResponseDTO] {
        let _ = try await req.jwt.selfflorshop.verify()
        let baseTokenPayload = try await req.jwt.selfflorshop.verifyBaseToken()
        //TODO: Usar internal token + userCic
        let companies: [CompanyResponseDTO] = try await self.companyManipulation.getWorkedCompanies(employeeCic: baseTokenPayload.sub.value, db: req.db)
        var companiesWithSuscription: [CompanyResponseDTO] = []
        companiesWithSuscription.reserveCapacity(companies.count)
        for company in companies {
            guard let subscription = try await Subscription.firstCurrent(companyCic: company.company_cic, on: req.db) else {
                companiesWithSuscription.append(company)
                continue
            }
            let suscriptionInfo = SuscriptionClientDTO(
                suscriptionCic: subscription.subscriptionCic,
                suscriptionExpireAt: subscription.endAt,
                planName: subscription.plan.name,
                planPrice: Money(subscription.plan.price)
            )
            let newCompany = CompanyResponseDTO(
                company_cic: company.company_cic,
                name: company.name,
                imageUrl: company.imageUrl,
                is_company_owner: company.is_company_owner,
                suscription: suscriptionInfo
            )
            companiesWithSuscription.append(newCompany)
        }
        return companiesWithSuscription
    }
    //MARK: GET: /company/cic?companyCic=3293F1F2-F6D9-4386-8CC9-857448F5618E
    @Sendable
    func getUserCompany(_ req: Request) async throws -> CompanyResponseDTO {
        guard let companyCic = try? req.query.get(String.self, at: "companyCic") else {
            throw APIError.business(.invalidRequest, message: "Must specify a companyCic id")
        }
        guard let baseTokenStr = req.headers.first(name: HTTPHeader.baseToken.rawValue) else {
            throw ServerAuthErrorCode.baseTokenMissing
        }
        let _ = try await req.jwt.selfflorshop.verify()
        let baseToken = try await req.jwt.selfflorshop.verifyBaseToken(baseTokenStr)
        guard let company = try await Company.getCompany(companyCic: companyCic, employeeCic: baseToken.sub.value, on: req.db) else {
            throw APIError.business(.companyNotFound, message: "Company not found")
        }
        return try await company.toDTO(employeeCic: baseToken.sub.value, on: req.db)
    }
    //MARK: POST: /company
    @Sendable
    func updateCompany(_ req: Request) async throws -> DefaultResponse {
        let _ = try await req.jwt.selfflorshop.verify()
        let scopedToken = try await req.jwt.selfflorshop.verifyScopedToken()
        let companyDTO = try req.content.decode(CompanyServerDTO.self)
        guard try await !Company.companyNameExist(name: companyDTO.companyName, on: req.db) else {
            throw APIError.business(.companyNameAlreadyExists, message: "Company name already exist")
        }
        guard let company = try await Company.findCompany(companyCic: scopedToken.companyCic, on: req.db) else {
            throw APIError.business(.companyNotFound, message: "Company not found")
        }
        company.name = companyDTO.companyName
        try await company.save(on: req.db)
        return DefaultResponse()
    }
    //MARK: POST: /company/register
    @Sendable
    func registerCompany(_ req: Request) async throws -> ScopedTokenWithRefreshResponse {
        let payload = try await req.jwt.selfflorshop.verifyBaseToken()
        let registerDTO = try req.content.decode(RegisterCompanyRequest.self)
        //TODO: Validate Payment
        let employeeSubsidiary = try await req.db.transaction { transaction -> EmployeeSubsidiary in
            guard let user: Employee = try await Employee.findEmployee(employeeCic: payload.sub.value, on: transaction) else {
                throw APIError.business(.employeeNotFound, message: "User not exist")
            }
            guard let userId = user.id else {
                throw InternalServerError("Failed to generate Id for user")
            }
            //user want to create a new company
            let newCompany = try await companyManipulation.saveCompany(
                companyName: registerDTO.company.companyName,
                ownerId: userId,
                ruc: registerDTO.company.ruc,
                imageUrl: registerDTO.company.imageUrl,
                on: transaction
            )
            guard let companyId = newCompany.id else {
                throw InternalServerError("Failed to generate id for new company")
            }
            let newSubsidiary = try await companyManipulation.saveSubsidiary(
                name: registerDTO.subsidiary.name,
                companyId: companyId,
                isActive: true,
                imageUrl: registerDTO.subsidiary.imageUrl,
                on: transaction
            )
            guard let subsidiaryId = newSubsidiary.id else {
                throw InternalServerError("Failed to generate id for new subsidiary")
            }
            let employeeSubsidiary = try await companyManipulation.assignEmployeeToSubsidiary(
                employeeId: userId,
                subsidiaryId: subsidiaryId,
                roleCic: nil,
                on: transaction
            )
            return employeeSubsidiary
        }
        let subsidiary = try await employeeSubsidiary.$subsidiary.get(on: req.db)
        let tokenString = try await TokenService.generateScopedToken(employeeSubsidiary: employeeSubsidiary, req: req)
        let refreshScopedToken = try await TokenService.getRefreshScopedToken(employeeSubsidiary: employeeSubsidiary, req: req)
        return ScopedTokenWithRefreshResponse(
            scopedToken: tokenString,
            refreshScopedToken: refreshScopedToken,
            subsidiaryCic: subsidiary.subsidiaryCic,
            subsidiaryName: subsidiary.name
        )
    }
    

}
