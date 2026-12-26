import Vapor
import Fluent
import FlorShopDTOs
import FlorShopAuthClient
import FlorShopNetworking

struct SubsidiaryController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let subsidiaries = routes.grouped("subsidiaries")
        subsidiaries.post(use: self.save)
    }
    @Sendable
    func save(req: Request) async throws -> DefaultResponse {
        guard let payload = req.scopedTokenPayload else {
            throw ServerAuthErrorCode.scopedTokenMissing
        }
        guard req.authorizationContext?.has(.manageSubsidiaries) == true else {
            throw APIError.auth(.permissionDenied, message: "El usuario no tiene permiso para administrar subsidiarias")
        }
        let subsidiaryDTO = try req.content.decode(SubsidiaryServerDTO.self).clean()
        try self.validateInput(dto: subsidiaryDTO)
        let responseString: String = try await req.db.transaction { transaction -> String in
            if let subsidiaryCic = subsidiaryDTO.subsidiaryCic {
                guard let subsidiary = try await Subsidiary.findSubsidiary(subsidiaryCic: subsidiaryCic, on: transaction) else {
                    throw APIError.business(.subsidiaryNotFound, message: "Subsidiaria no encontrada para ser actualizada")
                }
                guard !subsidiaryDTO.isEqual(to: subsidiary) else {
                    throw APIError.business(.subsidiaryUnchanged, message: "Not Updated, is equal")
                }
                //Update
                guard try await !Subsidiary.subsidiaryNameExist(name: subsidiaryDTO.name, on: transaction) else {
                    throw APIError.business(.subsidiaryNameAlreadyExists, message: "La subsidiaria con este nombre ya existe")
                }
                //TODO: First send a request a FlorShopAuth to update the name of company
                subsidiary.name = subsidiaryDTO.name
                subsidiary.imageUrl = subsidiaryDTO.imageUrl
                subsidiary.isActive = true
                try await subsidiary.update(on: transaction)
                return ("Updated")
            } else {//CREATE
                try await self.validateActiveSubsidiaryLimit(companyCic: payload.companyCic, on: transaction)
                guard try await !Subsidiary.subsidiaryNameExist(name: subsidiaryDTO.name, on: transaction) else {
                    throw APIError.business(.subsidiaryNameAlreadyExists, message: "La subsidiaria con este nombre ya existe")
                }
                guard let companyEntity = try await Company.findCompany(companyCic: payload.companyCic, on: transaction),
                      let companyEntityId = companyEntity.id else {
                    throw APIError.business(.companyNotFound, message: "La compañia no existe existe")
                }
                let subsidiaryNew = Subsidiary(
                    companyId: companyEntityId,
                    subsidiaryCic: UUID().uuidString,
                    name: subsidiaryDTO.name,
                    isActive: true,
                    imageUrl: subsidiaryDTO.imageUrl
                )
                try await subsidiaryNew.save(on: transaction)
                return ("Created")
            }
        }
        return DefaultResponse(message: responseString)
    }
    private func validateActiveSubsidiaryLimit(companyCic: String, on db: any Database) async throws {
        guard let subscription = try await Subscription.firstCurrent(companyCic: companyCic, on: db),
              let plan = try await Plan.getPlan(planCic: subscription.plan.planCic, on: db),
              let maxSubsidiaries = plan.features.first(where: { $0.key == .maxSubsidiaries })?.valueInt else {
            throw InternalServerError("No se encontró el límite de subsidiarias del plan")
        }

        let activeSubsidiaries = try await Subsidiary.activeCount(companyCic: companyCic, on: db)
        guard activeSubsidiaries < maxSubsidiaries else {
            throw APIError.business(.subsidiaryLimitReached, message: "Se alcanzó el límite de subsidiarias activas del plan")
        }
    }

    private func validateInput(dto: SubsidiaryServerDTO) throws {
        guard dto.name != "" else {
            throw APIError.business(.subsidiaryNameRequired, message: "El nombre de la subsidiaria no puede estar vacio")
        }
    }
    private func getSubsidiary(dto: SubsidiaryServerDTO, db: any Database) async throws -> Subsidiary? {
        return try await Subsidiary.query(on: db)
            .filter(\.$name == dto.name)
            .limit(1)
            .first()
    }
}
