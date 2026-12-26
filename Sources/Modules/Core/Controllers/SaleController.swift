import Vapor
import Fluent
import FlorShopDTOs
import FlorShopAuthClient
import FlorShopNetworking

struct SaleController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let sales = routes.grouped("sales")
        sales.post(use: self.save)
    }
    @Sendable
    func save(req: Request) async throws -> DefaultResponse {
        guard let payload = req.scopedTokenPayload else {
            throw ServerAuthErrorCode.scopedTokenMissing
        }
        guard req.authorizationContext?.has(.sellProducts) == true else {
            throw APIError.auth(.permissionDenied, message: "El usuario no tiene permiso para vender productos")
        }
        let saleTransactionDTO = try req.content.decode(RegisterSaleParameters.self)
        let date: Date = Date()
        guard !saleTransactionDTO.cart.cartDetails.isEmpty else {
            print("No se encontro productos en la solicitud de venta")
            throw APIError.business(.saleCartEmpty, message: "No se encontro productos en la solicitud de venta")
        }
        guard let employeeSubsidiaryId = try await EmployeeSubsidiary.findEmployeeSubsidiary(
            employeeCic: payload.sub.value,
            subsidiaryCic: payload.subsidiaryCic,
            on: req.db
        )?.id else {
            throw APIError.business(.employeeNotFound, message: "El empleado no existe para esta sucursal.")
        }
        //Agregamos detalles a la venta
        let responseString = try await req.db.transaction { transaction -> String in
            guard let subsidiaryEntity = try await Subsidiary.findSubsidiary(subsidiaryCic: payload.subsidiaryCic, on: transaction) else {
                throw APIError.business(.subsidiaryNotFound, message: "La subsidiaria no existe")
            }
            let customerEntity: Customer?
            if let customerCic = saleTransactionDTO.customerCic {
                guard let customer = try await Customer.findCustomer(customerCic: customerCic, on: transaction) else {
                    throw APIError.business(.customerNotFound, message: "El cliente no existe")
                }
                customerEntity = customer
            } else {
                customerEntity = nil
            }
            let saleNew = Sale(
                paymentType: saleTransactionDTO.paymentType,
                saleDate: date,
                total: saleTransactionDTO.cart.total,
                totalCharged: saleTransactionDTO.cart.totalRounded,
                roundingDifference: saleTransactionDTO.cart.totalRounded - saleTransactionDTO.cart.total,
                employeeSubsidiaryId: employeeSubsidiaryId,
                customerId: try customerEntity?.requireID()
            )
            try await saleNew.save(on: transaction)
            var totalOwn = 0
            for cartDetailDTO in saleTransactionDTO.cart.cartDetails {
                let productSubsidiary = try await reduceStock(cartDetailDTO: cartDetailDTO, subsidiaryCic: subsidiaryEntity.subsidiaryCic, db: transaction)
                let saleDetailNew = SaleDetail(
                    saleId: try saleNew.requireID(),
                    productName: productSubsidiary.product.productName,
                    barCode: productSubsidiary.product.barCode,
                    quantitySold: cartDetailDTO.quantity,
                    subtotal: cartDetailDTO.subtotal,
                    unitType: productSubsidiary.product.unitType,
                    unitCost: productSubsidiary.unitCost,
                    unitPrice: productSubsidiary.unitPrice,
                    imageUrl: productSubsidiary.product.imageUrl
                )
                try await saleDetailNew.save(on: transaction)
                switch productSubsidiary.product.unitType {
                case .unit:
                    totalOwn += cartDetailDTO.quantity * productSubsidiary.unitPrice
                case .kilo:
                    guard cartDetailDTO.quantity > 0 else { continue }
                    let precioEscalado = productSubsidiary.unitPrice * cartDetailDTO.quantity
                    let redondeado = (precioEscalado + 500) / 1000
                    totalOwn += max(1, redondeado)
                }
            }
            guard totalOwn == saleTransactionDTO.cart.total else {
                print("Monto no coincide con el calculo de la BD, calculo real: \(totalOwn) calculo enviado: \(saleTransactionDTO.cart.total)")
                throw APIError.business(.saleTotalMismatch, message: "Monto no coincide con el calculo de la BD, calculo real: \(totalOwn) calculo enviado: \(saleTransactionDTO.cart.total)")
            }
            if let customer = customerEntity {
                customer.lastDatePurchase = date
                if customer.totalDebt == 0 {
                    var calendario = Calendar.current
                    calendario.timeZone = TimeZone(identifier: "UTC")!
                    customer.dateLimit = calendario.date(byAdding: .day, value: customer.creditDays, to: date)!
                }
                if saleTransactionDTO.paymentType == .loan {
                    customer.firstDatePurchaseWithCredit = customer.totalDebt == 0 ? date : customer.firstDatePurchaseWithCredit
                    customer.totalDebt = customer.totalDebt + saleTransactionDTO.cart.total
                    if customer.totalDebt > customer.creditLimit && customer.isCreditLimitActive {
                        customer.isCreditLimit = true
                    } else {
                        customer.isCreditLimit = false
                    }
                }
                try await customer.update(on: transaction)
            }
            return ("Venta Exitosa")
        }
        return DefaultResponse(message: responseString)
    }
    private func reduceStock(cartDetailDTO: CartDetailServerDTO, subsidiaryCic: String, db: any Database) async throws -> ProductSubsidiary {
        guard let productSubsidiaryEntity = try await ProductSubsidiary.findProductSubsidiary(
            productCic: cartDetailDTO.productCic,
            subsidiaryCic: subsidiaryCic,
            on: db
        ) else {
            throw APIError.business(.productSubsidiaryNotFound, message: "No se encontro este producto en la subsidiaria")
        }
        if productSubsidiaryEntity.quantityStock >= cartDetailDTO.quantity {
            productSubsidiaryEntity.quantityStock -= cartDetailDTO.quantity
            try await productSubsidiaryEntity.update(on: db)
            return productSubsidiaryEntity
        } else {
            print("No hay stock suficiente")
            throw APIError.business(.outOfStock, message: "No hay stock suficiente")
        }
    }
}
