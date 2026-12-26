import Vapor
import FlorShopDTOs
import FlorShopAuthClient
import FlorShopNetworking
import Fluent

struct OrderController: RouteCollection {
    let authProvider: BillingAuthProvider
    let culqiProvider: CulqiProvider
    func boot(routes: any RoutesBuilder) throws {
        let orders = routes.grouped("orders")
        let authenticatedOrders = orders
            .grouped(BaseTokenMiddleware())
            .grouped(ScopedTokenMiddleware())
            .grouped(AuthorizationContextMiddleware { request, payload in
                try await AuthorizationController.authorizationContext(
                    employeeCic: payload.sub.value,
                    subsidiaryCic: payload.subsidiaryCic,
                    on: request.db
                )
            })
        authenticatedOrders.post(use: createOrder)
        let orderWebHook = orders.grouped("changed")
        orderWebHook.post(use: ordersChanged)
        let founder = orders.grouped("founder")
        founder
            .grouped(BaseTokenMiddleware())
            .grouped(ScopedTokenMiddleware())
            .grouped(AuthorizationContextMiddleware { request, payload in
                try await AuthorizationController.authorizationContext(
                    employeeCic: payload.sub.value,
                    subsidiaryCic: payload.subsidiaryCic,
                    on: request.db
                )
            })
            .post(use: createFounderSuscription)
    }
    
    private func authorizeBilling(request: Request, companyCic: String) throws {
        guard let payload = request.scopedTokenPayload else {
            throw ServerAuthErrorCode.scopedTokenMissing
        }
        guard payload.companyCic == companyCic else {
            throw APIError.auth(.scopedTokenCompanyMismatch, message: "El scoped token no pertenece a la compañía")
        }
        guard payload.isOwner || request.authorizationContext?.has(.manageBilling) == true else {
            throw APIError.auth(.permissionDenied, message: "No tienes permiso para administrar la facturación")
        }
    }

    //MARK: POST: /orders/founder
    @Sendable
    func createFounderSuscription(_ req: Request) async throws -> DefaultResponse {
        let _ = try await req.jwt.selfflorshop.verify()//Internal Token
        let baseTokenPayload = try await req.jwt.selfflorshop.verifyBaseToken()//BaseToken Token
        let dto = try req.content.decode(CreateOrderRequest.self)
        try authorizeBilling(request: req, companyCic: dto.companyCic)
        let response: UUID? = try await req.db.transaction { tx -> UUID? in
            var suscriptionEventId: UUID? = nil
            guard let plan = try await Plan.getActivePlan(planCic: dto.planCic, on: tx) else {
                throw APIError.business(.planNotFound, message: "Plan don't exist")
            }
            guard plan.price == 0 else {
                throw APIError.business(.planNotFounder, message: "Plan is not a founder")
            }
            guard let planId = plan.id else {
                throw InternalServerError("Plan id not generated")
            }
            let currentSus = try await Subscription.firstCurrent(companyCic: dto.companyCic, on: tx)
            switch try SuscriptionHelper.evaluateIntention(suscription: currentSus, newPlan: plan) {
            case .renew(let suscription):
                guard let newEndDate = Calendar.current.date(byAdding: .day, value: plan.interval.daysToAdd, to: suscription.endAt) else {
                    throw InternalServerError("No se pudo calcular la fecha de expiración de la suscripción")
                }
                suscription.endAt = newEndDate
                try await suscription.save(on: tx)
                guard let currentSusId = suscription.id else {
                    throw InternalServerError("Suscription no tiene un ID")
                }
                suscriptionEventId = currentSusId
            case .new:
                //TODO: Usar internal token + userCic
                let employeeOwnedCompanies = try await Company.companiesOwnedBy(employeeCic: baseTokenPayload.sub.value, on: tx)
                if let _ = try await Subscription.getFounderSubscription(employeeCompanies: employeeOwnedCompanies, on: tx) {
                    throw APIError.business(.founderPlanAlreadyUsed, message: "User already has a founder suscription in another company")
                }
                try await plan.$features.load(on: tx)
                let maxFounder: PlanFeature? = plan.features.filter { $0.key == .maxFounders } .first
                guard let features = maxFounder,
                      let currentAvailable = features.valueInt,
                      currentAvailable > 0 else {
                    throw APIError.business(.planNotAvailable, message: "Plan is not available")
                }
                features.valueInt = currentAvailable - 1
                if currentAvailable - 1 <= 0 {
                    plan.isActive = false
                    try await plan.save(on: tx)
                }
                try await features.save(on: tx)
                let startAt = Date()
                guard let endAt = Calendar.current.date(byAdding: .day, value: plan.interval.daysToAdd, to: startAt) else {
                    throw InternalServerError("No se pudo calcular la fecha de expiración de la suscripción")
                }
                guard let company = try await Company.findCompany(companyCic: dto.companyCic, on: tx) else {
                    throw APIError.business(.companyNotFound, message: "Company not founf")
                }
                let newSuscription = Subscription(
                    subscriptionCic: UUID().uuidString,
                    companyId: try company.requireID(),
                    planId: planId,
                    status: .active,
                    startAt: startAt,
                    endAt: endAt,
                    cancelAtPeriodEnd: true
                )
                try await newSuscription.save(on: tx)
                guard let currentSusId = newSuscription.id else {
                    throw InternalServerError("Suscription no tiene un ID")
                }
                suscriptionEventId = currentSusId
            case .upgrade:
                throw APIError.business(.planUpgradeNotAllowed, message: "No puedes actualizar a un plan más alto por este medio")
            case .downgrade:
                throw APIError.business(.planDowngradeNotAllowed, message: "No se permite bajar a un plan fundador luego de un plan de pago")
            }
            return suscriptionEventId
        }
        return DefaultResponse()
    }
    //MARK: POST: /orders
    @Sendable
    func createOrder(_ req: Request) async throws -> CreateOrderResponse {
        let _ = try await req.jwt.selfflorshop.verify()//Internal Token
        guard let baseTokenStr = req.headers.first(name: HTTPHeader.baseToken.rawValue) else {
            throw ServerAuthErrorCode.baseTokenMissing
        }
        print("[OrderController] BaseToken: \(baseTokenStr)")
        let baseToken: BaseTokenPayload = try await req.jwt.selfflorshop.verifyBaseToken(baseTokenStr)
        let dto = try req.content.decode(CreateOrderRequest.self)
        try authorizeBilling(request: req, companyCic: dto.companyCic)
        let response: CreateOrderResponse = try await req.db.transaction { tx -> CreateOrderResponse in
            guard let employee = try await Employee.query(on: tx)
                .filter(\.$employeeCic == baseToken.sub.value)
                .with(\.$identities)
                .first() else {
                throw APIError.business(.employeeNotFound, message: "Employee not exist")
            }
            let firstName = employee.name
            let phoneNumber = employee.phoneNumber
            guard let email = employee.identities.first?.email else {
                throw APIError.business(.employeeEmailMissing, message: "Employee don't have an email")
            }
            let currentSus = try await Subscription.firstCurrent(companyCic: dto.companyCic, on: tx)
            guard let plan = try await Plan.getPlan(planCic: dto.planCic, on: tx) else {
                throw APIError.business(.planNotFound, message: "Plan not exist")
            }
            let prorated: Bool
            let proratedPrice: Int
            if let currentSus {
                let daysRemaining = Calendar.current.dateComponents([.day], from: Date(), to: currentSus.endAt).day ?? 0
                if currentSus.plan.price == plan.price {
                    guard daysRemaining >= 0 && daysRemaining <= 5 else {
                        throw APIError.business(.subscriptionRenewalNotAllowed, message: "Para renovar son necesarios 5 dias de antelación antes de la fecha de vencimiento")
                    }
                    proratedPrice = plan.price
                    prorated = false
                } else if currentSus.plan.price < plan.price { //Quiere mejorar el plan por uno mas caro
                    let calendar = Calendar.current
                    let components = calendar.dateComponents([.day], from: currentSus.startAt, to: currentSus.endAt)
                    let totalDays = components.day ?? 0
                    let daysLeft = calendar.dateComponents([.day], from: Date(), to: currentSus.endAt).day ?? 0
                    let discount: Double = (Double(currentSus.plan.price) / Double(totalDays)) * Double(daysLeft)
                    let newPrice = Double(plan.price) - discount
                    proratedPrice = Int(newPrice)
                    prorated = true
                } else { //Quiere empeorar el plan por uno menor, mandarle un error
                    //Downgrade
                    //TODO: XD osea nunca va a poder bajar a un plan menor ?
                    //TODO: Meterlo en funciona para saber si es renovacion, upgrade, downgrade
//                    guard daysRemaining >= 0 && daysRemaining <= 5 else {
//                        throw APIError.business(.subscriptionRenewalNotAllowed, message: "Para renovar son necesarios 5 dias de antelación antes de la fecha de vencimiento")
//                    }
//                    prorated = false
//                    proratedPrice = plan.price
                    //TODO: Actualmente no soportado, falta concretar logica
                    throw APIError.business(.planNotAvailable, message: "Plan is not available")
                }
            } else {
                proratedPrice = plan.price
                prorated = false
            }
            let paymentCic = UUID().uuidString
            let request = CCreateOrderRequest(
                amount: proratedPrice,
                currencyCode: plan.currency.rawValue,
                description: plan.description,
                orderNumber: UUID().uuidString,
                expirationDate: Int(Date().addingTimeInterval(600).timeIntervalSince1970),//10 minutos
                clientDetails: CClientDetails(
                    firstName: firstName,
                    lastName: employee.lastName,
                    email: email,
                    phoneNumber: phoneNumber
                ),
                metadata: [
                    "paymentCic": paymentCic,
                    "planCic": dto.planCic,
                    "employeeCic": baseToken.sub.value,
                    "companyCic": dto.companyCic,
                    "prorated": prorated.description
                ]
            )
            let response: CCreateOrderResponse = try await culqiProvider.createOrder(request: request)
            if let paymentOld = try await Payment.find(culqiOrder: response.id, on: tx) {
                throw APIError.business(.paymentOrderAlreadyExists, message: "Culqi order already exist for payment with cic: \(paymentOld.paymentCic)")
            }
            guard let company = try await Company.findCompany(companyCic: dto.companyCic, on: tx) else {
                throw APIError.business(.companyNotFound, message: "Company not found")
            }
            guard let payerEmployee = try await Employee.findEmployee(employeeCic: baseToken.sub.value, on: tx) else {
                throw APIError.business(.employeeNotFound, message: "Employee not found")
            }
            let payment = Payment(
                paymentCic: paymentCic,
                subscriptionId: nil,
                planId: try plan.requireID(),
                companyId: try company.requireID(),
                payerEmployeeId: try payerEmployee.requireID(),
                amount: proratedPrice,
                currency: plan.currency,
                status: .pending,
                orderStatus: .pending,
                chargeStatus: .notGenerated,
                culqiOrder: response.id,
                culqiCharge: nil,
                prorated: prorated
            )
            try await payment.save(on: tx)
            return CreateOrderResponse(
                orderId: response.id,
                paymentCic: paymentCic,
                planName: plan.name,
                amount: response.amount,
                currency: response.currencyCode,
                email: email
            )
        }
        return response
    }
    
    //MARK: POST: /orders/changed
    @Sendable
    func ordersChanged(_ req: Request) async throws -> DefaultResponse {
        let dto = try req.content.decode(CCreateOrderResponse.self)
        print("[ordersChanged] dto: \(dto)")
        try await req.db.transaction { tx in
            let metadata = dto.metadata ?? [:]
            guard let paymentCic = metadata["paymentCic"],
                  let currency = Currency(rawValue: dto.currencyCode) else {
                // No romper webhook
                return
            }
            guard let payment = try await Payment.find(paymentCic: paymentCic, on: tx) else {
                // Idempotencia / tolerancia
                return
            }
            // 🔒 Validación de consistencia
            guard payment.culqiOrder == dto.id,
                  payment.amount == dto.amount,
                  payment.currency == currency else {
                return
            }
            switch dto.state {
            case "paid":
                if payment.orderStatus == .paid {
                    print("[OrderController] ordersChanged: already paid")
                    return
                }
                payment.status = .paid
                payment.orderStatus = .paid
            case "pending":
                if payment.orderStatus == .paid {
                    return
                }
                payment.status = .pending
                payment.orderStatus = .pending
            case "canceled":
                if payment.orderStatus != .pending {
                    return
                }
                payment.orderStatus = .canceled
            case "refunded":
                if payment.orderStatus == .refunded {
                    return
                }
                payment.status = .refunded
                payment.orderStatus = .refunded
            default:
                return
            }
            try await payment.save(on: tx)
        }
        return DefaultResponse()
    }
    
    //TODO: Quitar throws porque es una notificacion
    //TODO: Duplicado en Charge

}

struct SuscriptionHelper {
    enum PaymentIntention {
        case renew(suscription: Subscription)
        case new
        case upgrade(suscription: Subscription)
        case downgrade(suscription: Subscription)
    }
    static func evaluateIntention(suscription: Subscription?, newPlan: Plan) throws -> PaymentIntention {
        if let suscription {
            let daysRemaining = Calendar.current.dateComponents([.day], from: Date(), to: suscription.endAt).day ?? 0
            if suscription.plan.price == newPlan.price {
                guard daysRemaining >= 0 && daysRemaining <= 5 else {
                    throw APIError.business(.subscriptionRenewalNotAllowed, message: "Para renovar son necesarios 5 dias de antelación antes de la fecha de vencimiento")
                }
                return .renew(suscription: suscription)
            } else if suscription.plan.price < newPlan.price { //Quiere mejorar el plan por uno mas caro
                return .upgrade(suscription: suscription)
            } else { //Quiere empeorar el plan por uno menor
                guard daysRemaining >= 0 && daysRemaining <= 5 else {
                    throw APIError.business(.subscriptionRenewalNotAllowed, message: "Para renovar son necesarios 5 dias de antelación antes de la fecha de vencimiento")
                }
                return .downgrade(suscription: suscription)
            }
        } else {
            return .new
        }
    }
}
