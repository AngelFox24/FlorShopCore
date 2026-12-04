import Vapor
import Fluent
import FlorShopDTOs

extension AuthorizationResponse: @retroactive Content {}
extension ExchangeCodeResponse: @retroactive Content {}

struct AuthorizationController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        routes.grouped("authorization").post("check", use: check)
    }

    @Sendable
    func check(_ req: Request) async throws -> AuthorizationResponse {
        _ = try await req.jwt.selfflorshop.verify()
        let authorizationRequest = try req.content.decode(AuthorizationRequest.self)
        return try await Self.authorizationContext(
            employeeCic: authorizationRequest.employeeCic,
            subsidiaryCic: authorizationRequest.subsidiaryCic,
            on: req.db
        )
    }

    static func authorizationContext(
        employeeCic: String,
        subsidiaryCic: String,
        on db: any Database
    ) async throws -> AuthorizationResponse {
        guard let employeeSubsidiary = try await EmployeeSubsidiary.getSubsidiaryWhereEmployeeWorks(
            employeeCic: employeeCic,
            subsidiaryCic: subsidiaryCic,
            on: db
        ),
              employeeSubsidiary.isActive == true,
              employeeSubsidiary.role.isActive else {
            return AuthorizationResponse(permissions: [])
        }

        let rolePermissions = try await RolePermission.query(on: db)
            .filter(\.$role.$id == employeeSubsidiary.$role.id)
            .with(\.$permission)
            .all()

        return AuthorizationResponse(
            permissions: rolePermissions.map { $0.permission.key }
        )
    }
}
