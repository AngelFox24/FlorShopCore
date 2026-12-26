import Vapor
import Fluent
import FlorShopDTOs
import FlorShopAuthClient
import FlorShopNetworking

extension SuscriptionServerDTO: @retroactive Content {}

struct ChargeController: RouteCollection {
    let culqiProvider: CulqiProvider
    func boot(routes: any RoutesBuilder) throws {
        let charge = routes
            .grouped("charges")
            .grouped(BaseTokenMiddleware())
            .grouped(ScopedTokenMiddleware())
            .grouped(AuthorizationContextMiddleware { request, payload in
                try await AuthorizationController.authorizationContext(
                    employeeCic: payload.sub.value,
                    subsidiaryCic: payload.subsidiaryCic,
                    on: request.db
                )
            })
        charge.post(use: createCharge)
        routes.grouped("subscriptions").get("cic", use: getSubscriptionByCic)
    }

    @Sendable
    func getSubscriptionByCic(_ req: Request) async throws -> SuscriptionServerDTO {
        let _ = try await req.jwt.selfflorshop.verify()

        guard let suscriptionCic = try? req.query.get(String.self, at: "suscriptionCic") else {
            throw APIError.business(.invalidRequest, message: "Must specify a suscriptionCic")
        }

        guard let suscription = try await Subscription.query(on: req.db)
            .filter(Subscription.self, \.$subscriptionCic == suscriptionCic)
            .with(\.$plan)
            .first() else {
            throw APIError.business(.subscriptionNotFound, message: "suscription not found")
        }

        return suscription.toDTO()
    }

    //MARK: POST: /orders
    @Sendable
    func createCharge(_ req: Request) async throws -> CreateChargeResponse {
        let _ = try await req.jwt.selfflorshop.verify()//Internal Token
        guard let baseTokenStr = req.headers.first(name: HTTPHeader.baseToken.rawValue) else {
            throw ServerAuthErrorCode.baseTokenMissing
        }
        let baseToken: BaseTokenPayload = try await req.jwt.selfflorshop.verifyBaseToken()
        let dto = try req.content.decode(CreateChargeRequest.self)
        let response: OrderTransaction = try await req.db.transaction { tx -> OrderTransaction in
            //Guardamos el token del cargo
            guard let paymentDB = try await Payment.find(culqiOrder: dto.orderId, on: tx) else {
                throw InternalServerError("Culqi order not found")
            }
            guard dto.paymentCic == paymentDB.paymentCic else {
                throw APIError.business(.paymentDataMismatch, message: "paymentCic is not equal")
            }
            paymentDB.chargeStatus = .pending
            paymentDB.culqiCharge = dto.tokenId
            try await paymentDB.save(on: tx)
            guard let userIdentity = try await EmployeeIdentity.query(on: tx)
                .join(Employee.self, on: \Employee.$id == \EmployeeIdentity.$employee.$id)
                .filter(Employee.self, \.$employeeCic == baseToken.sub.value)
                .first() else {
                throw APIError.business(.employeeNotFound, message: "Employee not found")
            }
            async let orderResponseAsync: CCreateOrderResponse = self.culqiProvider.getOrder(orderId: dto.orderId)
            let orderResponse = try await orderResponseAsync
            let metadata: [String : String] = orderResponse.metadata ?? [:]
            guard let employeeCic = metadata["employeeCic"],
                  let companyCic = metadata["companyCic"],
                  let _ = metadata["planCic"],
                  let _ = metadata["paymentCic"],
                  let prorated = metadata["prorated"]?.getBool() else {
                throw APIError.business(.paymentOrderMalformed, message: "Culqi order malformed")
            }
            guard let paymentDB = try await Payment.find(culqiOrder: dto.orderId, on: tx) else {
                throw InternalServerError("Culqi order not found")
            }
            try await paymentDB.$company.load(on: tx)
            try await paymentDB.$payerEmployee.load(on: tx)
            try await paymentDB.$plan.load(on: tx)
            //Small validation
            try self.validateConsistency(payment: paymentDB, orderResponse: orderResponse)
            guard let scopedPayload = req.scopedTokenPayload else {
                throw ServerAuthErrorCode.scopedTokenMissing
            }
            guard scopedPayload.companyCic == paymentDB.company.companyCic else {
                throw APIError.auth(.scopedTokenCompanyMismatch, message: "El scoped token no pertenece a la compañía")
            }
            guard scopedPayload.isOwner || req.authorizationContext?.has(.manageBilling) == true else {
                throw APIError.auth(.permissionDenied, message: "No tienes permiso para administrar la facturación de esta compañía")
            }
            guard employeeCic == baseToken.sub.value else {
                throw APIError.business(.paymentDataMismatch, message: "User cic not match")
            }
            let request = CCreateChargeRequest(
                amount: paymentDB.plan.price,
                currency_code: paymentDB.plan.currency.rawValue,
                email: userIdentity.email,
                source_id: dto.tokenId,
                capture: nil,//TODO: Verificar si cobramos de inmediato o solo retenemos para confirmar despues
                description: paymentDB.plan.description,
                installments: nil,
                metadata: metadata,
                antifraud_details: nil,
                authentication_3DS: nil
            )
            let response: CCreateChargeResponse = try await culqiProvider.createCharge(request: request)
            let currentSus = try await Subscription.firstCurrent(companyCic: companyCic, on: tx)
            var newSus: UUID? = nil
            if response.isSuccessful {
                let suscriptionId: UUID//? = nil
                try await self.culqiProvider.deleteOrder(orderId: dto.orderId)
                if let currentSus {//si existe una suscription vigente
                    if prorated {//Si esta prorrateado, significa que es un plan mayor
                        //Crear nueva suscripcion y cancelar la anterior
                        currentSus.status = .canceled
                        try await currentSus.save(on: tx)
                        suscriptionId = try await startNewSuscription(payment: paymentDB, on: tx)
                        newSus = suscriptionId
                    } else {
                        //Actualizar suscription agregandole mas dias
                        //TODO: Validar que solo en 5 dias antes de vencer se pueda renovar
                        guard let newEndDate = Calendar.current.date(byAdding: .day, value: paymentDB.plan.interval.daysToAdd, to: currentSus.endAt) else {
                            throw InternalServerError("No se pudo calcular la fecha de expiración de la suscripción")
                        }
                        currentSus.endAt = newEndDate
                        try await currentSus.save(on: tx)
                        guard let currentSusId = currentSus.id else {
                            throw InternalServerError("Suscription no tiene un ID")
                        }
                        suscriptionId = currentSusId
                    }
                } else {//no existe una suscripcion vigente
                    suscriptionId = try await startNewSuscription(payment: paymentDB, on: tx)
                    newSus = suscriptionId
                }
                paymentDB.status = .paid
                paymentDB.orderStatus = .canceled
                paymentDB.chargeStatus = .paid
                paymentDB.$subscription.id = suscriptionId
                try await paymentDB.save(on: tx)
            } else {
                paymentDB.status = .failed
                paymentDB.chargeStatus = .failed
                try await paymentDB.save(on: tx)
            }
            return OrderTransaction(
                response: CreateChargeResponse(
                    chargeId: response.id,
                    planName: paymentDB.plan.name,
                    amount: response.amount,
                    currency: response.currencyCode,
                    email: userIdentity.email
                ),
                olderSuscriptionId: currentSus?.id,
                newSuscriptionId: newSus
            )
        }
        return response.response
    }
    //TODO: Quitar throws porque es una notificacion

    func startNewSuscription(payment: Payment, on db: any Database) async throws -> UUID {
        let startAt = Date()
        guard let endAt = Calendar.current.date(byAdding: .day, value: payment.plan.interval.daysToAdd, to: startAt) else {
            throw InternalServerError("No se pudo calcular la fecha de expiración de la suscripción")
        }
        let newSuscription = Subscription(
            subscriptionCic: UUID().uuidString,
            companyId: try payment.company.requireID(),
            planId: try payment.plan.requireID(),
            status: .active,
            startAt: startAt,
            endAt: endAt
        )
        try await newSuscription.save(on: db)
        return try newSuscription.requireID()
    }
    func validateConsistency(payment: Payment, orderResponse: CCreateOrderResponse) throws {
        let metadata: [String : String] = orderResponse.metadata ?? [:]
        guard let employeeCic = metadata["employeeCic"],
              let companyCic = metadata["companyCic"],
              let planCic = metadata["planCic"],
              let paymentCic = metadata["paymentCic"],
              let prorated = metadata["prorated"] else {
            throw APIError.business(.paymentOrderMalformed, message: "Culqi order malformed")
        }
        guard payment.paymentCic == paymentCic else {
            throw APIError.business(.paymentDataMismatch, message: "paymentCic not match")
        }
        guard payment.payerEmployee.employeeCic == employeeCic else {
            throw APIError.business(.paymentDataMismatch, message: "userCic not match")
        }
        guard payment.company.companyCic == companyCic else {
            throw APIError.business(.paymentDataMismatch, message: "companyCic not match")
        }
        guard payment.plan.planCic == planCic else {
            throw APIError.business(.paymentDataMismatch, message: "planCic not match")
        }
        guard payment.plan.currency.rawValue == orderResponse.currencyCode else {
            throw APIError.business(.paymentDataMismatch, message: "currencyCode not match")
        }
        guard orderResponse.state == "pending" else {
            throw APIError.business(.paymentNotPending, message: "currency order response is not pending")
        }
        guard payment.status == .pending else {
            throw APIError.business(.paymentNotPending, message: "payment general status is not pending")
        }
        guard payment.orderStatus == .pending else {
            throw APIError.business(.paymentNotPending, message: "payment order status is not pending")
        }
        guard payment.chargeStatus != .paid else {
            throw APIError.business(.paymentAlreadyPaid, message: "chargeStatus is paid")
        }
        guard let _ = prorated.getBool() else {
            throw APIError.business(.paymentOrderMalformed, message: "prorated is not boolean")
        }
        guard payment.amount == orderResponse.amount else {
            throw APIError.business(.paymentDataMismatch, message: "payment amount is not equal")
        }
    }
}

extension String {
    func getBool() -> Bool? {
        switch self.lowercased() {
        case "true", "yes", "1":
            return true
        case "false", "no", "0":
            return false
        default:
            return nil
        }
    }
}

struct OrderTransaction {
    let response: CreateChargeResponse
    let olderSuscriptionId: UUID?
    let newSuscriptionId: UUID?
}
