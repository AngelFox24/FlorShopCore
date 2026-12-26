import Vapor
import Fluent
import FlorShopDTOs
import FlorShopAuthClient
import FlorShopNetworking

struct ProductController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let products = routes.grouped("products")
        products.post(use: self.save)
        //        products.post("bulkCreate", use: self.bulkCreate)
    }
    //MARK: POST /producs
    @Sendable
    func save(req: Request) async throws -> DefaultResponse {
        guard let payload = req.scopedTokenPayload else {
            throw ServerAuthErrorCode.scopedTokenMissing
        }
        guard req.authorizationContext?.has(.manageProducts) == true else {
            throw APIError.auth(.permissionDenied, message: "El usuario no tiene permiso para administrar productos")
        }
        let productDTO = try req.content.decode(ProductServerDTO.self)
        guard productDTO.productName != "" else {
            throw APIError.business(.productNameRequired, message: "El nombre del producto no puede ser vacio")
        }
        let responseString: String = try await req.db.transaction { transaction -> String in
            guard let subsidiaryEntity = try await Subsidiary.findSubsidiary(subsidiaryCic: payload.subsidiaryCic, on: transaction),
                  let subsidiaryId = subsidiaryEntity.id else {
                throw APIError.business(.subsidiaryNotFound, message: "La subsidiaria no existe")
            }
            if let productCic = productDTO.productCic {//Tiene la intension de actualizar un producto
                var result = "Don't updated"
                guard let product = try await Product.findProduct(productCic: productCic, on: transaction) else {
                    throw APIError.business(.productNotFound, message: "El producto no existe para ser actualizado")
                }
                if !productDTO.isMainEqual(to: product) {
                    //Update
                    if product.productName != productDTO.productName {
                        guard try await !productNameExist(productDTO: productDTO, companyCic: payload.companyCic, db: transaction) else {
                            throw APIError.business(.productNameAlreadyExists, message: "El nombre del producto ya existe")
                        }
                        product.productName = productDTO.productName
                    }
                    if product.barCode != productDTO.barCode {
                        guard try await !productBarCodeExist(productDTO: productDTO, companyCic: payload.companyCic, db: transaction) else {
                            throw APIError.business(.productBarcodeAlreadyExists, message: "El codigo de barras del producto ya existe")
                        }
                        product.barCode = productDTO.barCode
                    }
                    product.unitType = productDTO.unitType
                    product.imageUrl = productDTO.imageUrl
                    try await product.update(on: transaction)
                    result = "Updated"
                }
                guard let productSubsidiary = try await ProductSubsidiary.findProductSubsidiary(
                    productCic: product.productCic,
                    subsidiaryCic: payload.subsidiaryCic,
                    on: transaction
                ) else {
                    throw APIError.business(.productSubsidiaryNotFound, message: "ProductSubsidiary no existe")
                }
                if !productDTO.isChildEqual(to: productSubsidiary) {
                    if productDTO.isActive && !productSubsidiary.isActive {
                        try await validateActiveProductLimit(
                            companyCic: payload.companyCic,
                            on: transaction
                        )
                    }
                    productSubsidiary.isActive = productDTO.isActive
                    productSubsidiary.expirationDate = productDTO.expirationDate
                    productSubsidiary.quantityStock = productDTO.quantityStock
                    productSubsidiary.unitCost = productDTO.unitCost
                    productSubsidiary.unitPrice = productDTO.unitPrice
                    try await productSubsidiary.update(on: transaction)
                    result = "Updated"
                }
                return result
            } else {
                guard let companyEntity = try await Company.findCompany(companyCic: payload.companyCic, on: transaction) else {
                    throw APIError.business(.companyNotFound, message: "La compañia no existe")
                }
                guard try await !productNameExist(productDTO: productDTO, companyCic: payload.companyCic, db: transaction) else {
                    throw APIError.business(.productNameAlreadyExists, message: "El nombre del producto ya existe")
                }
                guard try await !productBarCodeExist(productDTO: productDTO, companyCic: payload.companyCic, db: transaction) else {
                    throw APIError.business(.productBarcodeAlreadyExists, message: "El codigo de barras del producto ya existe")
                }
                //Create
                if productDTO.isActive {
                    try await validateActiveProductLimit(
                        companyCic: payload.companyCic,
                        on: transaction
                    )
                }
                let productNew = Product(
                    productCic: UUID().uuidString,
                    barCode: productDTO.barCode,
                    productName: productDTO.productName,
                    unitType: productDTO.unitType,
                    imageUrl: productDTO.imageUrl,
                    companyId: try companyEntity.requireID()
                )
                try await productNew.save(on: transaction)
                guard let productId = productNew.id else {
                    throw InternalServerError("Product id no encontrado")
                }
                let newProductSubsidiary = ProductSubsidiary(
                    productId: productId,
                    subsidiaryId: subsidiaryId,
                    isActive: productDTO.isActive,
                    expirationDate: productDTO.expirationDate,
                    quantityStock: productDTO.quantityStock,
                    unitCost: productDTO.unitCost,
                    unitPrice: productDTO.unitPrice
                )
                try await newProductSubsidiary.save(on: transaction)
                return ("Created")
            }
        }
        return DefaultResponse(message: responseString)
    }
    private func validateActiveProductLimit(companyCic: String, on db: any Database) async throws {
        guard let subscription = try await Subscription.firstCurrent(companyCic: companyCic, on: db),
              let plan = try await Plan.getPlan(planCic: subscription.plan.planCic, on: db),
              let maxProducts = plan.features.first(where: { $0.key == .maxProducts })?.valueInt else {
            throw InternalServerError("No se encontró el límite de productos del plan")
        }

        let activeProducts = try await ProductSubsidiary.activeProductCount(
            companyCic: companyCic,
            on: db
        )

        guard activeProducts < maxProducts else {
            throw APIError.business(.productLimitReached, message: "Se alcanzó el límite de productos activos del plan")
        }
    }

    private func productNameExist(productDTO: ProductServerDTO, companyCic: String, db: any Database) async throws -> Bool {
        guard productDTO.productName != "" else {
            print("Producto existe vacio aunque no exista xd")
            return true
        }
        //TODO: Put in Product Model
        let query = try await Product.query(on: db)
            .join(Company.self, on: \Company.$id == \Product.$company.$id)
            .filter(Product.self, \.$productName == productDTO.productName)
            .filter(Company.self, \.$companyCic == companyCic)
            .limit(1)
            .first()
        if query != nil {
            return true
        } else {
            return false
        }
    }
    private func productBarCodeExist(productDTO: ProductServerDTO, companyCic: String, db: any Database) async throws -> Bool {
        guard productDTO.barCode != "" else {
            print("Producto barcode vacio aunque no exista xd")
            return false
        }
        //TODO: Put in Product Model
        let query = try await Product.query(on: db)
            .join(Company.self, on: \Company.$id == \Product.$company.$id)
            .filter(Product.self, \.$barCode == productDTO.barCode)
            .filter(Company.self, \.$companyCic == companyCic)
            .limit(1)
            .first()
        if query != nil {
            return true
        } else {
            return false
        }
    }
    //    @Sendable
    //    func bulkCreate(req: Request) async throws -> DefaultResponse {
    //        //No controla elementos repetidos osea Update
    //        let productsDTO = try req.content.decode([ProductServerDTO].self)
    //
    //        // Iniciar la transacción
    //        return try await req.db.transaction { transaction in
    //            // Iterar sobre cada producto y guardarlo
    //            for productDTO in productsDTO {
    //                let _ = productDTO.imageUrl
    ////                if let imageUrl = imageUrlDTO?.toImageUrl() {
    ////                    try await imageUrl.save(on: transaction)
    ////                }
    //                let product = productDTO.toProduct()
    //                try await product.save(on: transaction)
    //            }
    //            return DefaultResponse(message: "Created")
    //        }
    //    }
}
