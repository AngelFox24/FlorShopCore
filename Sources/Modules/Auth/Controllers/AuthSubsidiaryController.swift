import Vapor
import Fluent
import FlorShopDTOs
import FlorShopNetworking

struct AuthSubsidiaryController: RouteCollection {
    let authProviderManager: AuthProviderManager
    let employeeManipulation: EmployeeManipulation
    let companyManipulation: CompanyManipulation
    func boot(routes: any RoutesBuilder) throws {
        let subsidiary = routes.grouped("subsidiary")
        subsidiary.get(use: getUserSubsidiaries)
        subsidiary.post(use: saveSubsidiary)
        let selecction = subsidiary.grouped("selection")
        selecction.get(use: selectSubsidiary)
        let billingSelection = subsidiary.grouped("billing-selection")
        billingSelection.get(use: selectBillingSubsidiary)
    }
    
    //Get: subsidiary?companyCic=89fsa78978as78ga789
    @Sendable
    func getUserSubsidiaries(_ req: Request) async throws -> [SubsidiaryResponseDTO] {
        guard let companyCic = try? req.query.get(String.self, at: "companyCic") else {
            throw APIError.business(.invalidRequest, message: "Must specify a subsidiary id")
        }
        let payload = try await req.jwt.selfflorshop.verifyBaseToken()
        let subsidiaries: [SubsidiaryResponseDTO] = try await companyManipulation.getEmployeeSubsidiariesWithInvitations(
            employeeCic: payload.sub.value,
            companyCic: companyCic,
            on: req.db
        )
        return subsidiaries
    }
    // Get: subsidiary/billing-selection?companyCic=89fsa78978as78ga789
    // Internal service authentication is required because Web performs this lookup server-side.
    @Sendable
    func selectBillingSubsidiary(req: Request) async throws -> ScopedTokenWithRefreshResponse {
        guard let companyCic = try? req.query.get(String.self, at: "companyCic") else {
            throw APIError.business(.invalidRequest, message: "Must specify a companyCic")
        }
        
        _ = try await req.jwt.selfflorshop.verify()
        
        guard let baseTokenString = req.headers.first(name: HTTPHeader.baseToken.rawValue) else {
            throw ServerAuthErrorCode.baseTokenMissing
        }
        let baseToken = try await req.jwt.selfflorshop.verifyBaseToken(baseTokenString)
        let employeeCic = baseToken.sub.value
        
        let employeeSubsidiaries = try await EmployeeSubsidiary.query(on: req.db)
            .join(Employee.self, on: \EmployeeSubsidiary.$employee.$id == \Employee.$id)
            .filter(Employee.self, \.$employeeCic == employeeCic)
            .filter(\.$isActive == true)
            .with(\.$subsidiary) { subsidiary in
                subsidiary.with(\.$company)
            }
            .with(\.$role)
            .all()
        
        for employeeSubsidiary in employeeSubsidiaries {
            let subsidiary = employeeSubsidiary.subsidiary
            let company = subsidiary.company
            guard company.companyCic == companyCic else {
                continue
            }
            
            let companyOwner = try await company.getOwner(on: req.db)
            let rolePermissions = try await RolePermission.query(on: req.db)
                .filter(\.$role.$id == employeeSubsidiary.$role.id)
                .with(\.$permission)
                .all()
            
            let canManageBilling = companyOwner.employeeCic == employeeCic
                || rolePermissions.contains { $0.permission.key == .manageBilling }
            
            guard canManageBilling else {
                continue
            }
            
            let tokenString = try await TokenService.generateScopedToken(
                employeeSubsidiary: employeeSubsidiary,
                req: req
            )
            let refreshScopedToken = try await TokenService.getRefreshScopedToken(
                employeeSubsidiary: employeeSubsidiary,
                req: req
            )
            
            return ScopedTokenWithRefreshResponse(
                scopedToken: tokenString,
                refreshScopedToken: refreshScopedToken,
                subsidiaryCic: subsidiary.subsidiaryCic,
                subsidiaryName: subsidiary.name
            )
        }
        
        throw APIError.auth(.permissionDenied, message: "El usuario no tiene permiso para administrar la facturación de esta compañía")
    }
    
    //Get: subsidiary/selection?cic=89fsa78978as78ga789
    @Sendable
    func selectSubsidiary(req: Request) async throws -> ScopedTokenWithRefreshResponse {
        guard let subsidiaryCic = try? req.query.get(String.self, at: "cic") else {
            throw APIError.business(.invalidRequest, message: "Must specify a subsidiary id")
        }
        // Obtener el usuario autenticado del JWT
        let payload = try await req.jwt.selfflorshop.verifyBaseToken()
        let employeeCic = payload.sub.value
        //TODO: Select Company and Subsidiary
        let employeeSubsidiary: EmployeeSubsidiary
        if let workEmployeeSubsidiary = try await EmployeeSubsidiary.getSubsidiaryWhereEmployeeWorks(
            employeeCic: employeeCic,
            subsidiaryCic: subsidiaryCic,
            on: req.db
        ) {
            employeeSubsidiary = workEmployeeSubsidiary
        } else {//Buscamos en la tabla de invitados
            guard let invitation = try await Invitation.findPendingInvitationsInSubsidiary(
                employeeCic: employeeCic,
                subsidiaryCic: subsidiaryCic,
                on: req.db
            ) else {
                throw APIError.business(.employeeSubsidiaryNotFound, message: "user not found in this subsidiary")
            }
            guard let invitedEmployeeId = invitation.invitedEmployee?.id else {
                throw InternalServerError("invited employee not found")
            }
            guard let subsidiaryId = invitation.subsidiary.id else {
                throw InternalServerError("subsidiary id not found")
            }
            let newEmployeeSubsidiary = EmployeeSubsidiary(
                employeeId: invitedEmployeeId,
                subsidiaryId: try invitation.subsidiary.requireID(),
                roleId: invitation.$role.id,
                isActive: true
            )
            invitation.status = .accepted
            try await newEmployeeSubsidiary.save(on: req.db)
            try await invitation.save(on: req.db)
            employeeSubsidiary = newEmployeeSubsidiary
        }
        //TODO: Cuando selecciona una subsidiaria donde aun no se ha registrado, entonces hay que registrarlo
        let tokenString = try await TokenService.generateScopedToken(employeeSubsidiary: employeeSubsidiary, req: req)
        let refreshScopedToken = try await TokenService.getRefreshScopedToken(employeeSubsidiary: employeeSubsidiary, req: req)//TODO: Buuuuug si vencio el refresh token se malogra todo
        let subsidiary = try await employeeSubsidiary.$subsidiary.get(on: req.db)
        return ScopedTokenWithRefreshResponse(
            scopedToken: tokenString,
            refreshScopedToken: refreshScopedToken,
            subsidiaryCic: subsidiary.subsidiaryCic,
            subsidiaryName: subsidiary.name
        )
    }
    //POST: subsidiary
    @Sendable
    func saveSubsidiary(_ req: Request) async throws -> DefaultResponse {
        let _ = try await req.jwt.selfflorshop.verify()
        let scopedToken = try await req.jwt.selfflorshop.verifyScopedToken()
        let registerDTO = try req.content.decode(RegisterSubsidiaryRequest.self)
        
        let employeeCic = scopedToken.sub.value
        try await req.db.transaction { transaction in
            if let subsidiaryCic = registerDTO.subsidiary.subsidiaryCic {//Enviar el subsidiaryCic tiene la intencion de actualizar
                //Update
                guard let subsidiary = try await Subsidiary.findSubsidiary(subsidiaryCic: subsidiaryCic, on: req.db) else {
                    throw APIError.business(.subsidiaryNotFound, message: "Subsidiary no encontrado para actualizar")
                }
                guard try await !Subsidiary.subsidiaryNameExist(name: registerDTO.subsidiary.name, on: req.db) else {
                    throw APIError.business(.subsidiaryNameAlreadyExists, message: "Subsidiary name already exist")
                }
                subsidiary.name = registerDTO.subsidiary.name
                try await subsidiary.save(on: req.db)
            } else {//Create
                try await self.validateActiveSubsidiaryLimit(companyCic: scopedToken.companyCic, on: transaction)
                guard let employee: Employee = try await Employee.findEmployee(employeeCic: employeeCic, on: transaction) else {
                    throw InternalServerError("Failed to find employee")
                }
                guard let company = try await Company.findCompany(companyCic: scopedToken.companyCic, on: transaction),
                      let companyId = company.id else {
                    throw InternalServerError("Failed to find company")
                }
                let newSubsidiary = try await companyManipulation.saveSubsidiary(
                    name: registerDTO.subsidiary.name,
                    companyId: companyId,
                    isActive: true,
                    imageUrl: registerDTO.subsidiary.imageUrl,
                    on: transaction
                )
                let _ = try await companyManipulation.assignEmployeeToSubsidiary(
                    employeeId: try employee.requireID(),
                    subsidiaryId: try newSubsidiary.requireID(),
                    roleCic: registerDTO.roleCic,
                    on: transaction
                )
            }
        }

        return DefaultResponse()
    }

    private func validateActiveSubsidiaryLimit(companyCic: String, on db: any Database) async throws {
        guard let company = try await Company.findCompany(companyCic: companyCic, on: db),
              let companyId = company.id else {
            throw APIError.business(.companyNotFound, message: "La compañía no existe")
        }

        let maxSubsidiaries: Int
        if let currentSuscription = try await Subscription.firstCurrent(companyCic: company.companyCic, on: db),
           let limit = (try await currentSuscription.$plan.get(on: db)).features.first(where: { $0.key == .maxSubsidiaries })?.valueInt {
            maxSubsidiaries = limit
        } else {
            throw InternalServerError("No se encontró el límite de subsidiarias del plan")
        }

        let activeSubsidiaries = try await Subsidiary.query(on: db)
            .filter(\.$company.$id == companyId)
            .filter(\.$isActive == true)
            .count()

        guard activeSubsidiaries < maxSubsidiaries else {
            throw APIError.business(.subsidiaryLimitReached, message: "Se alcanzó el límite de subsidiarias activas del plan")
        }
    }
}
