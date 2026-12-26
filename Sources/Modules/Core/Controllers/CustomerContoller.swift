import Vapor
import Fluent
import FlorShopDTOs
import FlorShopAuthClient
import FlorShopNetworking

struct CustomerContoller: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let customers = routes.grouped("customers")
        customers.post(use: self.save)
        customers.post("payDebt", use: self.payDebt)
    }
    @Sendable
    func save(req: Request) async throws -> DefaultResponse {
        guard let payload = req.scopedTokenPayload else {
            throw ServerAuthErrorCode.scopedTokenMissing
        }
        guard req.authorizationContext?.has(.manageCustomers) == true else {
            throw APIError.auth(.permissionDenied, message: "El usuario no tiene permiso para administrar clientes")
        }
        let customerDTO = try req.content.decode(CustomerServerDTO.self)
        let responseString: String = try await req.db.transaction { transaction -> String in
            if let customerCic = customerDTO.customerCic {//tiene la intencion de actualizar
                guard let customer = try await Customer.findCustomer(customerCic: customerCic, on: transaction) else {
                    throw APIError.business(.customerNotFound, message: "El cliente no existe para ser actualizado")
                }
                if customer.name != customerDTO.name || customer.lastName != customerDTO.lastName {
                    guard try await !customerFullNameExist(customerDTO: customerDTO, db: transaction) else {
                        throw APIError.business(.customerNameAlreadyExists, message: "El nombre y apellido del cliente ya existe")
                    }
                    customer.name = customerDTO.name
                    customer.lastName = customerDTO.lastName
                }
                if customerDTO.isActive && !customer.isActive {
                    try await validateActiveCustomerLimit(
                        companyCic: payload.companyCic,
                        on: transaction
                    )
                }
                customer.isActive = customerDTO.isActive
                customer.creditDays = customerDTO.creditDays
                customer.creditLimit = customerDTO.creditLimit
                customer.isCreditLimitActive = customerDTO.isCreditLimitActive
                customer.isDateLimitActive = customerDTO.isDateLimitActive
                customer.phoneNumber = customerDTO.phoneNumber
                customer.imageUrl = customerDTO.imageUrl
                //TODO: Use calculated variables
                if customerDTO.isDateLimitActive && customer.totalDebt > 0,
                   let firstDatePurchaseWithCredit = customer.firstDatePurchaseWithCredit {
                    var calendar = Calendar.current
                    calendar.timeZone = TimeZone(identifier: "UTC")!
                    customer.dateLimit = calendar.date(byAdding: .day, value: customer.creditDays, to: firstDatePurchaseWithCredit)!
                    let finalDelDia = calendar.date(bySettingHour: 23, minute: 59, second: 59, of: Date())!
                    customer.isDateLimit = customer.dateLimit < finalDelDia
                }
                customer.isCreditLimit = customer.isCreditLimitActive ? customer.totalDebt >= customer.creditLimit : false
                try await customer.update(on: transaction)
                return ("Updated")
            } else {
                //Create
                guard let companyEntity = try await Company.findCompany(companyCic: payload.companyCic, on: transaction),
                      let companyEntityId = companyEntity.id else {
                    throw APIError.business(.companyNotFound, message: "La compañia no existe")
                }
                guard try await !customerFullNameExist(customerDTO: customerDTO, db: transaction) else {
                    throw APIError.business(.customerNameAlreadyExists, message: "El nombre y apellido del cliente ya existe")
                }
                if customerDTO.isActive {
                    try await validateActiveCustomerLimit(
                        companyCic: payload.companyCic,
                        on: transaction
                    )
                }
                let customerNew = Customer(
                    customerCic: UUID().uuidString,
                    isActive: customerDTO.isActive,
                    name: customerDTO.name,
                    lastName: customerDTO.lastName,
                    totalDebt: 0,
                    creditScore: 0,
                    creditDays: customerDTO.creditDays,
                    isCreditLimitActive: customerDTO.isCreditLimitActive,
                    isCreditLimit: false,//TODO: Delete this atribute
                    isDateLimitActive: customerDTO.isDateLimitActive,
                    isDateLimit: false,
                    dateLimit: customerDTO.dateLimit,
                    firstDatePurchaseWithCredit: nil,
                    lastDatePurchase: customerDTO.lastDatePurchase,
                    phoneNumber: customerDTO.phoneNumber,
                    creditLimit: customerDTO.creditLimit,
                    imageUrl: customerDTO.imageUrl,
                    companyCic: companyEntity.companyCic,
                    companyId: companyEntityId
                )
                try await customerNew.save(on: transaction)
                return ("Created")
            }
        }
        return DefaultResponse(message: responseString)
    }
    private func validateActiveCustomerLimit(companyCic: String, on db: any Database) async throws {
        guard let subscription = try await Subscription.firstCurrent(companyCic: companyCic, on: db),
              let plan = try await Plan.getPlan(planCic: subscription.plan.planCic, on: db),
              let maxCustomers = plan.features.first(where: { $0.key == .maxCustomers })?.valueInt else {
            throw InternalServerError("No se encontró el límite de clientes del plan")
        }

        let activeCustomers = try await Customer.activeCount(
            companyCic: companyCic,
            on: db
        )

        guard activeCustomers < maxCustomers else {
            throw APIError.business(.customerLimitReached, message: "Se alcanzó el límite de clientes activos del plan")
        }
    }

    //MARK: POST: /customers/payDebt
    @Sendable
    func payDebt(req: Request) async throws -> PayCustomerDebtClientDTO {
        guard req.scopedTokenPayload != nil else {
            throw ServerAuthErrorCode.scopedTokenMissing
        }
        guard req.authorizationContext?.has(.collectCustomerDebts) == true else {
            throw APIError.auth(.permissionDenied, message: "El usuario no tiene permiso para cobrar deudas de clientes")
        }
        let payCustomerDebtParameters = try req.content.decode(PayCustomerDebtServerDTO.self)
        print("[payDebt] customerCic=\(payCustomerDebtParameters.customerCic) amount=\(payCustomerDebtParameters.amount)")
        guard let customer = try await Customer.findCustomer(customerCic: payCustomerDebtParameters.customerCic, on: req.db) else {
            throw APIError.business(.customerNotFound, message: "El cliente no existe")
        }
        print("[payDebt] customer found totalDebt=\(customer.totalDebt)")
        guard payCustomerDebtParameters.amount > 0 else {
            throw APIError.business(.invalidAmount, message: "El monto debe ser mayor a 0")
        }
        let remainingMoney = try await req.db.transaction { transaction -> Int in
            var customerTotalDebt = customer.totalDebt
            var remainingMoney = payCustomerDebtParameters.amount
            print("[payDebt] transaction start customerTotalDebt=\(customerTotalDebt) remainingMoney=\(remainingMoney)")
            let sales = try await getSalesWithDebt(customerCic: payCustomerDebtParameters.customerCic, db: transaction)
            print("[payDebt] sales with debt count=\(sales.count)")
            for sale in sales {
                let subtotal = sale.details.reduce(0) { $0 + ($1.unitPrice * $1.quantitySold) }

                print("[payDebt] evaluating sale cic=\(sale.id) paymentType=\(sale.paymentType) subtotal=\(subtotal)")
                print("[payDebt] before remainingMoney=\(remainingMoney) customerTotalDebt=\(customerTotalDebt)")

                if remainingMoney >= subtotal && customerTotalDebt >= subtotal {
                    remainingMoney -= subtotal
                    sale.paymentType = PaymentType.cash
                    customerTotalDebt -= subtotal

                    print("[payDebt] sale fully paid subtotal=\(subtotal)")
                    print("[payDebt] after remainingMoney=\(remainingMoney) customerTotalDebt=\(customerTotalDebt)")

                    try await sale.update(on: transaction)
                } else {
                    print("[payDebt] sale skipped remainingMoney=\(remainingMoney) subtotal=\(subtotal) customerTotalDebt=\(customerTotalDebt)")
                }
            }
            print("[payDebt] transaction end customerTotalDebt=\(customerTotalDebt) remainingMoney=\(remainingMoney)")
            customer.totalDebt = customerTotalDebt
            customer.isCreditLimit = customer.isCreditLimitActive ? customer.totalDebt > customer.creditLimit : false
            customer.isDateLimit = customer.isDateLimitActive ? Date() > customer.dateLimit : false
            try await customer.update(on: transaction)
            return remainingMoney
        }
        print("[payDebt] finished change=\(remainingMoney)")
        return PayCustomerDebtClientDTO(
            customerCic: payCustomerDebtParameters.customerCic,
            change: remainingMoney
        )
    }
    //TODO: Optimize this with pagination
    private func getSalesWithDebt(customerCic: String, db: any Database) async throws -> [Sale] {
        let sales = try await Sale.query(on: db)
            .join(Customer.self, on: \Customer.$id == \Sale.$customer.$id)
            .filter(Customer.self, \.$customerCic == customerCic)
            .filter(\.$paymentType == .loan)
            .with(\.$details)
            .sort(\.$createdAt, .ascending)
            .all()
        print("[payDebt] getSalesWithDebt customerCic=\(customerCic)")
        print("[payDebt] getSalesWithDebt found \(sales.count) sales")
        return sales
    }
    private func customerFullNameExist(customerDTO: CustomerServerDTO, db: any Database) async throws -> Bool {
        let name = customerDTO.name
        let lastName = customerDTO.lastName
        let query = try await Customer.query(on: db)
            .filter(\.$name == name)
            .filter(\.$lastName == lastName)
            .first()
        if query != nil {
            return true
        } else {
            return false
        }
    }
}
