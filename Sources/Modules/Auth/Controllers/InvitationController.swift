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
    }
    //GET: /invitation
    @Sendable
    func getInvitations(_ req: Request) async throws -> [InvitationClientDTO] {
        let baseToken = try await req.jwt.selfflorshop.verifyBaseToken()
        guard let employee = try await Employee.findEmployee(employeeCic: baseToken.sub.value, on: req.db) else {
            throw Abort(.badRequest, reason: "Employee not found")
        }
        try await employee.$identities.load(on: req.db)
        let invitations = try await Invitation.findUnclaimedPendingInvitations(emails: employee.identities.map(\.email), on: req.db)
        for invitation in invitations {
            try await invitation.$role.load(on: req.db)
            try await invitation.$subsidiary.load(on: req.db)
        }
        return invitations.mapToListDTO()
    }
    //POST: /invitation
    @Sendable
    func registerInvitation(_ req: Request) async throws -> DefaultResponse {
        let scopedToken = try await req.jwt.selfflorshop.verifyScopedToken()
        //TODO: Validate ScopedToken role
        guard let employee = try await Employee.findEmployee(employeeCic: scopedToken.sub.value, on: req.db) else {
            throw Abort(.badRequest, reason: "Employee not found")
        }
        guard let subsidiary = try await Subsidiary.findSubsidiary(subsidiaryCic: scopedToken.subsidiaryCic, on: req.db) else {
            throw Abort(.badRequest, reason: "subsidiary not found")
        }
        let invitationRequest = try req.content.decode(InvitationRequest.self)
        guard let role = try await Role.query(on: req.db)
            .filter(\.$roleCic == invitationRequest.roleCic)
            .filter(\.$subsidiary.$id == subsidiary.requireID())
            .first() else {
            throw Abort(.badRequest, reason: "role not found for subsidiary")
        }
        guard role.roleName != "owner" else {
            throw Abort(.badRequest, reason: "Owner role can't be assigned")
        }
        try await validateEmployeeLimit(
            companyCic: scopedToken.companyCic,
            on: req.db
        )

        let invitedEmployee: EmployeeIdentity? = try await EmployeeIdentity.findFirstEmployeeIdentity(email: invitationRequest.email, on: req.db)
        let expirationData = Date().addingTimeInterval(60 * 60 * 24 * 10)//10 dias
        //TODO: Validar que no existe ese usuario como invitado
        let newInvitation = Invitation(
            invitedByEmployeeId: try employee.requireID(),
            invitedEmployeeId: invitedEmployee?.employee.id,
            //si el usuario invitado si tiene registro se le asigna
            subsidiaryId: try subsidiary.requireID(),
            roleId: try role.requireID(),
            invitationCic: UUID().uuidString,
            email: invitationRequest.email,
            status: .pending,
            expiredAt: expirationData
        )
        try await newInvitation.save(on: req.db)
        return DefaultResponse()
    }

    private func validateEmployeeLimit(companyCic: String, on db: any Database) async throws {
        guard let subscription = try await Subscription.firstCurrent(companyCic: companyCic, on: db),
              let plan = try await Plan.getPlan(planCic: subscription.plan.planCic, on: db),
              let maxEmployees = plan.features.first(where: { $0.key == .maxEmployees })?.valueInt else {
            throw Abort(.forbidden, reason: "No se encontró el límite de empleados del plan")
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
            throw Abort(.forbidden, reason: "Se alcanzó el límite de empleados del plan")
        }
    }
}
