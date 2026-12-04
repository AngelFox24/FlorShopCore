import Fluent
import FlorShopDTOs
import struct Foundation.UUID

final class PlatformAppConfig: Model, @unchecked Sendable {
    static let schema = "app_configs"
    @ID(key: .id) var id: UUID?
    @Field(key: "platform") var platform: Platform
    @Field(key: "minimum_version") var minimumVersion: String
    @Field(key: "latest_version") var latestVersion: String
    @Field(key: "force_update") var forceUpdate: Bool
    @Field(key: "maintenance_mode") var maintenanceMode: Bool
    
    init() {}
    
    init(
        platform: Platform,
        minimumVersion: String,
        latestVersion: String,
        forceUpdate: Bool = false,
        maintenanceMode: Bool = false
    ) {
        self.platform = platform
        self.minimumVersion = minimumVersion
        self.latestVersion = latestVersion
        self.forceUpdate = forceUpdate
        self.maintenanceMode = maintenanceMode
    }
}

extension PlatformAppConfig {
    func toDTO() -> AppConfigDTO {
        AppConfigDTO(
            platform: platform,
            minimumVersion: minimumVersion,
            latestVersion: latestVersion,
            forceUpdate: forceUpdate,
            maintenanceMode: maintenanceMode
        )
    }

    static func find(platform: Platform, on db: any Database) async throws -> PlatformAppConfig? {
        try await query(on: db).filter(\.$platform == platform).first()
    }
}
