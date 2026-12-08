import Fluent
import Foundation
import FlorShopDTOs

final class Permission: Model, @unchecked Sendable {
    static let schema = "permissions"
    @ID(key: .id) var id: UUID?
    @Field(key: "permission_cic") var permissionCic: String
    @Field(key: "name") var name: String
    @Field(key: "key") var key: PermissionKey
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    
    init() {}
    
    init(
        permissionCic: String,
        name: String,
        key: PermissionKey
    ) {
        self.permissionCic = permissionCic
        self.name = name
        self.key = key
    }
}

extension Permission {
    func toClientDTO() -> PermissionClientDTO {
        PermissionClientDTO(
            permissionCic: permissionCic,
            name: name,
            key: key
        )
    }
}

extension Array where Element == Permission {
    func mapToListDTO() -> [PermissionClientDTO] {
        return self.compactMap({$0.toClientDTO()})
    }
}
