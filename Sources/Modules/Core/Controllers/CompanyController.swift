import Vapor
import Fluent
import FlorShopDTOs
import FlorShopAuthClient
import FlorShopNetworking

struct CompanyController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let companies = routes.grouped("companies")
        companies.get(use: self.test)
        companies.post(use: self.save)
    }
    @Sendable
    func test(req: Request) async throws -> Response {
        return Response(status: .ok, body: "Ok")
    }
    //MARK: POST: /companies
    @Sendable
    func save(req: Request) async throws -> DefaultResponse {
        guard let payload = req.scopedTokenPayload else {
            throw ServerAuthErrorCode.scopedTokenMissing
        }
        guard req.authorizationContext?.has(.editCompany) == true else {
            throw APIError.auth(.permissionDenied, message: "El usuario no tiene permiso para editar la compañía")
        }
        let companyDTO = try req.content.decode(CompanyServerDTO.self).clean()
        try companyDTO.validate()
        let responseText: String
        if let company = try await Company.findCompany(companyCic: payload.companyCic, on: req.db) {
            guard !companyDTO.isEqual(to: company) else {
                return DefaultResponse(message: "Not Updated, is equal")
            }
            //TODO: Segregate this in a function
            company.name = companyDTO.companyName
            company.ruc = companyDTO.ruc
            company.imageUrl = companyDTO.imageUrl
            try await company.update(on: req.db)
            responseText = "Updated"
        } else {
            responseText = "Only one company per server"
        }
        return DefaultResponse(message: responseText)
    }
}

extension CompanyServerDTO {
    func validate() throws {
        guard self.companyName != "" else {
            throw APIError.business(.companyNameRequired, message: "El nombre de la compañia no puede estar vacio")
        }
        guard self.ruc != "" else {
            throw APIError.business(.companyRucRequired, message: "El RUC de la compañia no puede estar vacio")
        }
    }
}
