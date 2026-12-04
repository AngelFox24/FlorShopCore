import Fluent
import FlorShopDTOs
import struct Foundation.UUID

struct CreatePermission: AsyncMigration {
    func prepare(on database: any Database) async throws {
        try await database.schema(Permission.schema).id()
            .field("permission_cic", .string, .required)
            .field("name", .string, .required)
            .field("key", .string, .required)
            .field("created_at", .datetime, .required)
            .field("updated_at", .datetime)
            .unique(on: "permission_cic")
            .unique(on: "key")
            .create()

        for seed in Self.defaultPermissions {
            let permission = Permission(
                permissionCic: UUID().uuidString,
                name: seed.name,
                key: seed.key
            )
            try await permission.save(on: database)
        }
    }

    func revert(on database: any Database) async throws {
        try await database.schema(Permission.schema).delete()
    }

    private static let defaultPermissions: [PermissionSeed] = [
        .init(name: "Vender productos", key: .sellProducts),
        .init(name: "Agregar empleados", key: .addEmployees),
        .init(name: "Editar empleados", key: .editEmployees),
        .init(name: "Eliminar empleados", key: .deleteEmployees),
        .init(name: "Editar compañía", key: .editCompany),
        .init(name: "Administrar subsidiarias", key: .manageSubsidiaries),
        .init(name: "Administrar productos", key: .manageProducts),
        .init(name: "Administrar clientes", key: .manageCustomers),
        .init(name: "Cobrar deudas de clientes", key: .collectCustomerDebts),
        .init(name: "Administrar roles", key: .manageRoles)
    ]
}

private struct PermissionSeed {
    let name: String
    let key: PermissionKey
}
