import Fluent
import Vapor

final class InternalService: Model, @unchecked Sendable {
    static let schema = "internal_services"
    @ID(key: .id) var id: UUID?
    @Field(key: "service_name") var serviceName: String
    @Field(key: "secret_hash") var secretHash: String
    @Field(key: "is_active") var isActive: Bool
    @Field(key: "scopes") var scopes: [String]
    @Timestamp(key: "created_at", on: .create) var createdAt: Date?
    @Timestamp(key: "updated_at", on: .update) var updatedAt: Date?
    
    init() {}
    
    init(
        serviceName: String,
        secretHash: String,
        isActive: Bool = true,
        scopes: [String] = []
    ) {
        self.serviceName = serviceName
        self.secretHash = secretHash
        self.isActive = isActive
        self.scopes = scopes
    }
}

extension InternalService {
    static func find(serviceName: String, password: String, on db: any Database) async throws -> InternalService? {
        guard let service = try await query(on: db)
            .filter(\.$serviceName == serviceName)
            .filter(\.$isActive == true)
            .first(),
            try Bcrypt.verify(password, created: service.secretHash) else { return nil }
        return service
    }
}
