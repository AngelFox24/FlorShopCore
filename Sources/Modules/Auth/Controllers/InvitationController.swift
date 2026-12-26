import Vapor
import Fluent
import FlorShopDTOs

struct InvitationController: RouteCollection {
    let authProviderManager: AuthProviderManager
    let employeeManipulation: EmployeeManipulation
    func boot(routes: any RoutesBuilder) throws {
        let invitation = routes.grouped("invitation")
        invitation.get(use: getInvitations)
        invitation.post(use: registerInvitation)
        invitation.post(":invitationCic", "accept", use: acceptInvitation)
        invitation.post(":invitationCic", "reject", use: rejectInvitation)
        invitation.post(":invitationCic", "revoke", use: revokeInvitation)
        let subsidiaryInvitation = routes.grouped("subsidiary-invitations")
        subsidiaryInvitation.get(use: getSubsidiaryInvitations)
    }
    //MARK: GET: /invitation
    @Sendable
    func getInvitations(_ req: Request) async throws -> [InvitationClientDTO] {
        let baseToken = try await req.jwt.selfflorshop.verifyBaseToken()
        guard let employee = try await Employee.findEmployee(employeeCic: baseToken.sub.value, on: req.db) else {
            throw APIError.business(.employeeNotFound, message: "Employee not found")
        }
        try await employee.$identities.load(on: req.db)
        let invitations = try await Invitation.findPendingInvitations(
            employeeCic: employee.employeeCic,
            emails: employee.identities.map(\.email),
            on: req.db
        )
        for invitation in invitations {
            try await invitation.$role.load(on: req.db)
            try await invitation.$subsidiary.load(on: req.db)
            try await invitation.subsidiary.$company.load(on: req.db)
        }
        return invitations.mapToListDTO()
    }
    //MARK: GET: /subsidiary-invitations
    @Sendable
    func getSubsidiaryInvitations(_ req: Request) async throws -> [InvitationClientDTO] {
        let scopedToken = try await req.jwt.selfflorshop.verifyScopedToken()
        let invitations = try await Invitation.findSubsidiaryPendingInvitations(
            subsidiaryCic: scopedToken.subsidiaryCic,
            on: req.db
        )
        for invitation in invitations {
            try await invitation.$role.load(on: req.db)
            try await invitation.$subsidiary.load(on: req.db)
            try await invitation.subsidiary.$company.load(on: req.db)
        }
        return invitations.mapToListDTO()
    }
    //MARK: POST: /invitation
    @Sendable
    func registerInvitation(_ req: Request) async throws -> DefaultResponse {
        let scopedToken = try await req.jwt.selfflorshop.verifyScopedToken()
        //TODO: Validate ScopedToken role
        guard let employee = try await Employee.findEmployee(employeeCic: scopedToken.sub.value, on: req.db) else {
            throw APIError.business(.employeeNotFound, message: "Employee not found")
        }
        guard let subsidiary = try await Subsidiary.findSubsidiary(subsidiaryCic: scopedToken.subsidiaryCic, on: req.db) else {
            throw APIError.business(.subsidiaryNotFound, message: "subsidiary not found")
        }
        let invitationRequest = try req.content.decode(InvitationRequest.self)
        guard let role = try await Role.query(on: req.db)
            .filter(\.$roleCic == invitationRequest.roleCic)
            .filter(\.$subsidiary.$id == subsidiary.requireID())
            .first() else {
            throw APIError.business(.roleNotFound, message: "role not found for subsidiary")
        }
        guard role.roleName != "owner" else {
            throw APIError.business(.roleOwnerReserved, message: "Owner role can't be assigned")
        }
        let invitedEmployee: EmployeeIdentity? = try await EmployeeIdentity.findFirstEmployeeIdentity(
            email: invitationRequest.email,
            on: req.db
        )
        let subsidiaryId = try subsidiary.requireID()

        // Si el empleado ya pertenece a la subsidiaria no hace falta invitarlo.
        if let invitedEmployee,
           try await EmployeeSubsidiary.findEmployeeSubsidiary(
               employeeCic: invitedEmployee.employee.employeeCic,
               subsidiaryCic: subsidiary.subsidiaryCic,
               on: req.db
           ) != nil {
            throw APIError.business(.employeeAlreadyInSubsidiary, message: "El empleado ya pertenece a esta subsidiaria")
        }

        // Solo puede existir una invitación por email y subsidiaria.
        let existingInvitation = try await Invitation.query(on: req.db)
            .filter(\.$email == invitationRequest.email)
            .filter(\.$subsidiary.$id == subsidiaryId)
            .first()

        if let existingInvitation {
            switch existingInvitation.status {
            case .pending:
                throw APIError.business(.invitationAlreadyPending, message: "El empleado ya tiene una invitación pendiente para esta subsidiaria")
            case .accepted:
                throw APIError.business(.invitationAlreadyAccepted, message: "La invitación ya fue aceptada para esta subsidiaria")
            default:
                break
            }
        }

        try await validateEmployeeLimit(
            companyCic: scopedToken.companyCic,
            on: req.db
        )

        let expirationData = Date().addingTimeInterval(60 * 60 * 24 * 10)//10 dias

        if let existingInvitation {
            // Rechazada, revocada o expirada: se reactiva como una nueva invitación.
            existingInvitation.status = .pending
            existingInvitation.$invitedByEmployee.id = try employee.requireID()
            existingInvitation.$invitedEmployee.id = invitedEmployee?.employee.id
            existingInvitation.$role.id = try role.requireID()
            existingInvitation.invitationCic = UUID().uuidString
            existingInvitation.expiredAt = expirationData
            try await existingInvitation.save(on: req.db)
            return DefaultResponse()
        }

        let newInvitation = Invitation(
            invitedByEmployeeId: try employee.requireID(),
            invitedEmployeeId: invitedEmployee?.employee.id,
            //si el usuario invitado si tiene registro se le asigna
            subsidiaryId: subsidiaryId,
            roleId: try role.requireID(),
            invitationCic: UUID().uuidString,
            email: invitationRequest.email,
            status: .pending,
            expiredAt: expirationData
        )
        try await newInvitation.save(on: req.db)
        return DefaultResponse()
    }

    //MARK: POST: /invitation/:invitationCic/accept
    @Sendable
    func acceptInvitation(_ req: Request) async throws -> DefaultResponse {
        guard let invitationCic = req.parameters.get("invitationCic") else {
            throw APIError.business(.invalidRequest, message: "Missing invitationCic")
        }

        // El empleado autenticado es quien acepta la invitación.
        let baseToken = try await req.jwt.selfflorshop.verifyBaseToken()
        guard let employee = try await Employee.findEmployee(employeeCic: baseToken.sub.value, on: req.db) else {
            throw APIError.business(.employeeNotFound, message: "Employee not found")
        }
        let employeeId = try employee.requireID()
        try await employee.$identities.load(on: req.db)
        let employeeEmails = Set(employee.identities.map { $0.email.lowercased() })

        try await req.db.transaction { transaction in
            guard let invitation = try await Invitation.query(on: transaction)
                .filter(\.$invitationCic == invitationCic)
                .with(\.$role)
                .with(\.$subsidiary)
                .first() else {
                throw APIError.business(.invitationNotFound, message: "Invitation not found")
            }
            guard invitation.status == .pending else {
                throw APIError.business(.invitationNotPending, message: "Invitation is not pending")
            }
            guard invitation.expiredAt >= Date() else {
                throw APIError.business(.invitationExpired, message: "Invitation expired")
            }
            guard employeeEmails.contains(invitation.email.lowercased()) else {
                throw APIError.business(.invitationEmailMismatch, message: "This invitation belongs to another email")
            }
            let newMembership = EmployeeSubsidiary(
                employeeId: employeeId,
                subsidiaryId: invitation.$subsidiary.id,
                roleId: invitation.$role.id,
                isActive: true
            )
            try await newMembership.save(on: transaction)
            
            invitation.$invitedEmployee.id = employeeId
            invitation.status = .accepted
            try await invitation.save(on: transaction)
        }

        return DefaultResponse()
    }

    //MARK: POST: /invitation/:invitationCic/reject
    @Sendable
    func rejectInvitation(_ req: Request) async throws -> DefaultResponse {
        guard let invitationCic = req.parameters.get("invitationCic") else {
            throw APIError.business(.invalidRequest, message: "Missing invitationCic")
        }

        // El empleado autenticado rechaza la invitación enviada a su email.
        let baseToken = try await req.jwt.selfflorshop.verifyBaseToken()
        guard let employee = try await Employee.findEmployee(employeeCic: baseToken.sub.value, on: req.db) else {
            throw APIError.business(.employeeNotFound, message: "Employee not found")
        }
        let employeeId = try employee.requireID()
        try await employee.$identities.load(on: req.db)
        let employeeEmails = Set(employee.identities.map { $0.email.lowercased() })

        try await req.db.transaction { transaction in
            guard let invitation = try await Invitation.query(on: transaction)
                .filter(\.$invitationCic == invitationCic)
                .first() else {
                throw APIError.business(.invitationNotFound, message: "Invitation not found")
            }
            guard invitation.status == .pending else {
                throw APIError.business(.invitationNotPending, message: "Invitation is not pending")
            }
            guard employeeEmails.contains(invitation.email.lowercased()) else {
                throw APIError.business(.invitationEmailMismatch, message: "This invitation belongs to another email")
            }

            invitation.$invitedEmployee.id = employeeId
            invitation.status = .rejected
            try await invitation.save(on: transaction)
        }

        return DefaultResponse()
    }

    //MARK: POST: /invitation/:invitationCic/revoke
    //TODO: Hacer idenpotente
    @Sendable
    func revokeInvitation(_ req: Request) async throws -> DefaultResponse {
        guard let invitationCic = req.parameters.get("invitationCic") else {
            throw APIError.business(.invalidRequest, message: "Missing invitationCic")
        }

        let scopedToken = try await req.jwt.selfflorshop.verifyScopedToken()
        guard let subsidiary = try await Subsidiary.findSubsidiary(
            subsidiaryCic: scopedToken.subsidiaryCic,
            on: req.db
        ) else {
            throw APIError.business(.subsidiaryNotFound, message: "subsidiary not found")
        }

        // Solo el owner de la compañía o un empleado con addEmployees puede revocar.
        let isOwner = scopedToken.isOwner
        let authorization = try await AuthorizationController.authorizationContext(
            employeeCic: scopedToken.sub.value,
            subsidiaryCic: scopedToken.subsidiaryCic,
            on: req.db
        )
        let canAddEmployees = authorization.permissions.contains(.addEmployees)
        guard isOwner || canAddEmployees else {
            throw APIError.auth(.permissionDenied, message: "El usuario no tiene permiso para revocar invitaciones")
        }

        let subsidiaryId = try subsidiary.requireID()
        try await req.db.transaction { transaction in
            guard let invitation = try await Invitation.query(on: transaction)
                .filter(\.$invitationCic == invitationCic)
                .first() else {
                throw APIError.business(.invitationNotFound, message: "Invitation not found")
            }
            guard invitation.$subsidiary.id == subsidiaryId else {
                throw APIError.business(.invitationNotFound, message: "Invitation not found for this subsidiary")
            }
            guard invitation.status == .pending else {
                throw APIError.business(.invitationNotPending, message: "Invitation is not pending")
            }

            invitation.status = .revoked
            try await invitation.save(on: transaction)
        }

        return DefaultResponse()
    }

    private func validateEmployeeLimit(companyCic: String, on db: any Database) async throws {
        guard let subscription = try await Subscription.firstCurrent(companyCic: companyCic, on: db),
              let plan = try await Plan.getPlan(planCic: subscription.plan.planCic, on: db),
              let maxEmployees = plan.features.first(where: { $0.key == .maxEmployees })?.valueInt else {
            throw InternalServerError("No se encontró el límite de empleados del plan")
        }

        let activeEmployees = try await EmployeeSubsidiary.activeCount(
            companyCic: companyCic,
            on: db
        )
        let pendingInvitations = try await Invitation.pendingEmployeeCount(
            companyCic: companyCic,
            on: db
        )

        guard activeEmployees + pendingInvitations < maxEmployees else {
            throw APIError.business(.employeeLimitReached, message: "Se alcanzó el límite de empleados del plan")
        }
    }
}
