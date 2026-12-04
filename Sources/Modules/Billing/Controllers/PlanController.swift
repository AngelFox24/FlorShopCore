import Vapor
import Fluent
import FlorShopDTOs
import FlorShopAuthClient
import FlorShopNetworking

struct PlanController: RouteCollection {
    let authProvider: BillingAuthProvider
    func boot(routes: any RoutesBuilder) throws {
        let plans = routes.grouped("plans")
        plans.get(use: getAllActivePlans)
        plans.post(use: createPlans)
        let features = plans.grouped("features")
        features.post(use: addPlanFeatures)
        let companies = plans.grouped("companies")
        companies.get(use: getCompaniesWithPlan)
        let company = plans.grouped("company")
        company.get(use: getCompanyWithPlan)
        let planCic = plans.grouped("cic")
        planCic.get(use: getPlanByCic)
        let plan = plans.grouped("plan")
        plan.get(use: getPlanWebByCic)
        let available = plans.grouped("available")
        available.get(use: getAllAvailablePlans)
    }
    
    //MARK: GET: plans/cic?planCic=2660F849-7CC3-43D5-9487-4676D8098BFC
    @Sendable
    func getPlanByCic(_ req: Request) async throws -> PlanDTO {//Para Auth en Valkey Event
        let _ = try await req.jwt.florshop.verify()
        guard let planCic = try? req.query.get(String.self, at: "planCic") else {
            throw Abort(.badRequest, reason: "Must specify a planCic id")
        }
        guard let plan = try await Plan.getPlan(planCic: planCic, on: req.db) else {
            throw Abort(.notFound, reason: "plan not found")
        }
        try await plan.$features.load(on: req.db)
        return plan.toDTO()
    }
    //MARK: GET: plans/plan?planCic=2660F849-7CC3-43D5-9487-4676D8098BFC
    @Sendable
    func getPlanWebByCic(_ req: Request) async throws -> PlanWebClientDTO {//Para Web
        let _ = try await req.jwt.florshop.verify()
        guard let planCic = try? req.query.get(String.self, at: "planCic") else {
            throw Abort(.badRequest, reason: "Must specify a planCic id")
        }
        guard let plan = try await Plan.getPlan(planCic: planCic, on: req.db) else {
            throw Abort(.notFound, reason: "plan not found")
        }
        try await plan.$features.load(on: req.db)
        return plan.toModel()
    }
    //MARK: GET: /plans
    @Sendable
    func getAllActivePlans(_ req: Request) async throws -> [PlanWebClientDTO] {
        let _ = try await req.jwt.florshop.verify()
        let plans: [PlanWebClientDTO] = try await Plan.getAllActivePlans(on: req.db)
        var availablePlans: [PlanWebClientDTO] = []
        if let founder = plans.filter({ $0.price.cents == 0 }).first {
            if try await hasFounderSlotsAvailable(plan: founder, on: req.db) {
                availablePlans = plans
            } else {
                availablePlans = plans.filter { $0.price.cents != 0 }
            }
        } else {
            availablePlans = plans
        }
        return availablePlans
    }
    //MARK: GET: /plans/available?companyCic=2660F849-7CC3-43D5-9487-4676D8098BFC
    @Sendable
    func getAllAvailablePlans(_ req: Request) async throws -> [PlanWebClientDTO] {
        //INPUT
        guard let companyCic = try? req.query.get(String.self, at: "companyCic") else {
            throw Abort(.badRequest, reason: "Must specify a companyCic")
        }
        //JWT
        let _ = try await req.jwt.florshop.verify()
        guard let baseTokenStr = req.headers.first(name: HTTPHeader.baseToken.rawValue) else {
            throw Abort(.unauthorized, reason: "Missing user token")
        }
        let _ = try await req.jwt.florshop.verifyBaseToken(baseTokenStr)
        //LOGIC
        // 1. Obtain all companies of the user (needed for founder-plan cross‑company check)
        //TODO: Usar internal token + userCic
        let userCompanies = try await self.authProvider.getCompanies(baseToken: baseTokenStr, on: req)
        
        // 2. Fetch the current active subscription for this company (if any) including its plan
        let subscription = try await Subscription.firstCurrent(companyCic: companyCic, on: req.db)
        
        let daysRemaining: Int? = subscription.flatMap {
            Calendar.current.dateComponents([.day], from: Date(), to: $0.endAt).day
        }
        let isInRenewalWindow: Bool = {
            guard let days = daysRemaining else { return false }
            return days >= 0 && days <= 5
        }()
        
        let currentPlanPrice: Int? = subscription?.plan.price          // price is stored as cents (Int)
        let currentPlanCic: String? = subscription?.plan.planCic
        
        // 3. Get all active plans (DTOs)
        let allPlans = try await Plan.getAllActivePlans(on: req.db)
        // --- Filtering ---
        var availablePlans: [PlanWebClientDTO] = []
        
        for plan in allPlans {
            let isFounderPlan = (plan.price.cents == 0)
            
            if isFounderPlan {
                // 🏷️ Founder‑plan inclusion rules
                if let currentPrice = currentPlanPrice, currentPrice == 0,
                   let currentCic = currentPlanCic {
                    // Renewal case: current subscription is the founder plan.
                    // Include ONLY if we are inside the renewal window and it is the same plan.
                    if plan.planCic == currentCic && isInRenewalWindow {
                        availablePlans.append(plan)
                    }
                } else if currentPlanPrice == nil {
                    // New subscription (no active plan for this company).
                    // Include if:
                    //   • there are still slots left for the founder plan, and
                    //   • the user does NOT already have a founder plan in another company.
                    let slotsOk = try await hasFounderSlotsAvailable(plan: plan, on: req.db)
                    let noOtherFounder = try await !Subscription.userHasFounderElsewhere(
                        excluding: companyCic,
                        companies: userCompanies,
                        on: req.db
                    )
                    if slotsOk && noOtherFounder {
                        availablePlans.append(plan)
                    }
                }
                // If there is an active subscription but it is NOT founder,
                // the founder plan is not offered as a downgrade.
                
            } else {
                // 💰 Paid plans (price > 0)
                if let currentPrice = currentPlanPrice {
                    let planPrice = plan.price.cents
                    
                    if planPrice == currentPrice {
                        // Same price → renewal, only inside the 5‑day window
                        if isInRenewalWindow {
                            availablePlans.append(plan)
                        }
                    } else if planPrice > currentPrice {
                        // Higher price → upgrade, always allowed
                        availablePlans.append(plan)
                    } else {
                        // Lower price → downgrade, only inside the window
                        if isInRenewalWindow {
                            availablePlans.append(plan)
                        }
                    }
                } else {
                    // No active subscription → all paid plans are available
                    availablePlans.append(plan)
                }
            }
        }
        return availablePlans
    }
    func hasFounderSlotsAvailable(plan: PlanWebClientDTO,on db: any Database) async throws -> Bool {
        guard plan.price.cents == 0 else {
            return false   // founder plan not active at all
        }
        let features = try await PlanFeature.getPlanFeatures(planCic: plan.planCic, on: db)
        guard let maxFoundersFeature = features.first(where: { $0.key == .maxFounders }),
              let currentAvailable = maxFoundersFeature.valueInt else {
            return false
        }
        return currentAvailable > 0
    }
    //MARK: POST: /plans
    @Sendable
    func createPlans(_ req: Request) async throws -> String {
        let planDTO = try req.content.decode(CreatePlanRequest.self)
        let planCic: String = try await req.db.transaction { tx -> String in
            guard try await !Plan.nameExist(name: planDTO.name, on: tx) else {
                throw Abort(.conflict, reason: "Plan name already exists")
            }
            let plan = Plan(
                planCic: UUID().uuidString,
                name: planDTO.name,
                description: planDTO.description,
                price: planDTO.price,
                currency: planDTO.currency,
                interval: planDTO.interval,
                isActive: planDTO.isActive
            )
            try await plan.save(on: tx)
            return plan.planCic
        }

        // Publicar únicamente después de que la transacción haya confirmado.
        return planCic
    }
    //MARK: POST: /plans/features
    @Sendable
    func addPlanFeatures(_ req: Request) async throws -> DefaultResponse {
        let dto = try req.content.decode(CreatePlanFeaturesRequest.self)
        
        try await req.db.transaction { tx in
            guard let plan = try await Plan.getPlan(planCic: dto.planCic, on: tx) else {
                throw Abort(.notFound, reason: "Plan not found")
            }
            guard let planId = plan.id else {
                throw Abort(.internalServerError)
            }
            let features: [PlanFeature] = try await PlanFeature.getPlanFeatures(planCic: dto.planCic, on: tx)
            let featuresMap = Dictionary(uniqueKeysWithValues: features.map { ($0.key, $0) })
            
            for item in dto.features {
                let valuesCount = [
                    item.valueInt != nil,
                    item.valueString != nil,
                    item.valueBool != nil
                ].filter { $0 }.count
                
                guard valuesCount == 1 else {
                    throw Abort(.badRequest, reason: "Feature must have exactly one value")
                }
                if let existing = featuresMap[item.key] {
                    existing.label = item.label
                    existing.isWebVisible = item.isWebVisible
                    existing.valueInt = item.valueInt
                    existing.valueString = item.valueString
                    existing.valueBool = item.valueBool
                    try await existing.save(on: tx)
                } else {
                    let feature = PlanFeature(
                        planId: planId,
                        key: item.key,
                        label: item.label,
                        isWebVisible: item.isWebVisible,
                        valueInt: item.valueInt,
                        valueString: item.valueString,
                        valueBool: item.valueBool
                    )
                    try await feature.save(on: tx)
                }
            }
        }

        // Publicar una sola instantánea completa después del commit.
        return DefaultResponse()
    }
    
    //MARK: GET: /plans/companies
    @Sendable
    func getCompaniesWithPlan(_ req: Request) async throws -> [CompanyResponseDTO] {
        let _ = try await req.jwt.florshop.verify()
        guard let baseTokenStr = req.headers.first(name: HTTPHeader.baseToken.rawValue) else {
            throw Abort(.unauthorized, reason: "Missing user token")
        }
        print("[OrderController] BaseToken: \(baseTokenStr)")
        let _: BaseTokenPayload = try await req.jwt.florshop.verifyBaseToken()
        //TODO: Usar internal token + userCic
        let companies: [CompanyResponseDTO] = try await self.authProvider.getCompanies(baseToken: baseTokenStr, on: req)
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
                is_company_owner: company.is_company_owner,
                suscription: suscriptionInfo
            )
            companiesWithSuscription.append(newCompany)
        }
        return companiesWithSuscription
    }
    
    //MARK: GET: /plans/company?companyCic=3293F1F2-F6D9-4386-8CC9-857448F5618E
    @Sendable
    func getCompanyWithPlan(_ req: Request) async throws -> CompanyResponseDTO {
        guard let companyCic = try? req.query.get(String.self, at: "companyCic") else {
            throw Abort(.badRequest, reason: "Must specify a companyCic id")
        }
        guard let baseTokenStr = req.headers.first(name: HTTPHeader.baseToken.rawValue) else {
            throw Abort(.unauthorized, reason: "Missing user token")
        }
        let _ = try await req.jwt.florshop.verify()
        let _: BaseTokenPayload = try await req.jwt.florshop.verifyBaseToken()
        //TODO: Usar internal token + userCic
        let company: CompanyResponseDTO = try await self.authProvider.getCompany(companyCic: companyCic, baseToken: baseTokenStr, on: req)
        guard let subscription = try await Subscription.firstCurrent(companyCic: company.company_cic, on: req.db) else {
            return company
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
            is_company_owner: company.is_company_owner,
            suscription: suscriptionInfo
        )
        return newCompany
    }
    

}
