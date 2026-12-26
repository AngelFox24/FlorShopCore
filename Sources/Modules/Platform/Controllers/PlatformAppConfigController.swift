import Fluent
import Vapor
import FlorShopDTOs

struct PlatformAppConfigController: RouteCollection {
    func boot(routes: any RoutesBuilder) throws {
        let group = routes.grouped("appconfig")
        
        group.get(use: getByPlatform)
        group.post(use: create)
        group.put(use: update)
    }
    //POST: appconfig/
    @Sendable
    func create(req: Request) async throws -> AppConfigDTO {
        let dto = try req.content.decode(AppConfigDTO.self)
        
        let config = PlatformAppConfig(
            platform: dto.platform,
            minimumVersion: dto.minimumVersion,
            latestVersion: dto.latestVersion,
            forceUpdate: dto.forceUpdate,
            maintenanceMode: dto.maintenanceMode
        )
        
        try await config.save(on: req.db)
        
        return config.toDTO()
    }
    //GET: appconfig?platform=iOS
    @Sendable
    func getByPlatform(req: Request) async throws -> AppConfigDTO {
        guard let platform: String = req.query["platform"],
              let platformEnum = Platform(rawValue: platform) else {
            throw APIError.business(.unsupportedPlatform, message: "Unsupported or missing platform")
        }
        
        guard let config = try await PlatformAppConfig.query(on: req.db)
            .filter(PlatformAppConfig.self, \.$platform == platformEnum)
            .first()
        else {
            throw APIError.business(.appConfigNotFound, message: "App config not found")
        }
        
        return config.toDTO()
    }
    //PUT: appconfig?id=987fa789f7sa7f
    @Sendable
    func update(req: Request) async throws -> AppConfigDTO {
        guard let idS: String = req.query["id"],
              let id = UUID(uuidString: idS),
              let config = try await PlatformAppConfig.find(id, on: req.db)
        else {
            throw APIError.business(.appConfigNotFound, message: "App config not found")
        }
        
        let dto = try req.content.decode(AppConfigDTO.self)
        
        config.platform = dto.platform
        config.minimumVersion = dto.minimumVersion
        config.latestVersion = dto.latestVersion
        config.forceUpdate = dto.forceUpdate
        config.maintenanceMode = dto.maintenanceMode
        
        try await config.save(on: req.db)
        
        return config.toDTO()
    }
}
