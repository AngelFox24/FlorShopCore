import Vapor
import Fluent
import FlorShopDTOs

extension RoleClientDTO: @retroactive Content {}

struct RoleController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        routes.grouped("roles").post(use: save)
    }

    @Sendable
    func save(_ req: Request) async throws -> DefaultResponse {
        let scopedToken = try await req.jwt.selfflorshop.verifyScopedToken()
        let request = try req.content.decode(RoleServerDTO.self)

        guard let userSubsidiary = try await EmployeeSubsidiary.getSubsidiaryWhereEmployeeWorks(
            employeeCic: scopedToken.sub.value,
            subsidiaryCic: scopedToken.subsidiaryCic,
            on: req.db
        ) else {
            throw APIError.auth(.permissionDenied, message: "El usuario no pertenece a esta subsidiaria")
        }

        let currentRole = try await userSubsidiary.$role.get(on: req.db)
        let currentRolePermissions = try await RolePermission.query(on: req.db)
            .filter(\.$role.$id == currentRole.requireID())
            .with(\.$permission)
            .all()

        let canManageRoles = scopedToken.isOwner
            || currentRolePermissions.contains { $0.permission.key == .manageRoles }

        guard currentRole.isActive, canManageRoles else {
            throw APIError.auth(.permissionDenied, message: "El usuario no tiene permiso para administrar roles")
        }

        let subsidiaryId = userSubsidiary.$subsidiary.id
        let normalizedRoleName = request.roleName.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !normalizedRoleName.isEmpty else {
            throw APIError.business(.roleNameRequired, message: "El nombre del rol no puede estar vacío")
        }

        let role: Role
        let isEditing = !(request.roleCic?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

        if isEditing, let roleCic = request.roleCic {
            guard let existingRole = try await Role.query(on: req.db)
                .filter(\.$roleCic == roleCic)
                .filter(\.$subsidiary.$id == subsidiaryId)
                .first() else {
                throw APIError.business(.roleNotFound, message: "El rol no existe en esta subsidiaria")
            }

            guard !existingRole.isSystemRole else {
                throw APIError.business(.systemRoleNotEditable, message: "Los roles del sistema no se pueden editar")
            }

            guard normalizedRoleName.lowercased() != "owner" else {
                throw APIError.business(.roleOwnerReserved, message: "No se puede utilizar el nombre owner")
            }

            existingRole.roleName = normalizedRoleName
            if let isActive = request.isActive {
                existingRole.isActive = isActive
            }
            try await existingRole.update(on: req.db)
            role = existingRole

            try await RolePermission.query(on: req.db)
                .filter(\.$role.$id == existingRole.requireID())
                .delete()
        } else {
            guard normalizedRoleName.lowercased() != "owner" else {
                throw APIError.business(.roleOwnerReserved, message: "No se puede crear otro rol owner")
            }

            let newRole = Role(
                subsidiaryId: subsidiaryId,
                roleCic: UUID().uuidString,
                roleName: normalizedRoleName,
                isActive: request.isActive ?? true
            )
            try await newRole.save(on: req.db)
            role = newRole
        }

        let permissions = try await Permission.query(on: req.db).all()
        let selectedPermissions = permissions.filter { request.permissions.contains($0.key) }

        for permission in selectedPermissions {
            try await RolePermission(
                roleId: try role.requireID(),
                permissionId: try permission.requireID()
            ).save(on: req.db)
        }

        return DefaultResponse()
    }
}
