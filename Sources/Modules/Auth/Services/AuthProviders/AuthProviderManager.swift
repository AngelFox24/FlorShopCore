import Vapor
import FlorShopDTOs

actor AuthProviderManager {
    private let providers: [any AuthProviderProtocol]

    init(providers: [any AuthProviderProtocol]) {
        self.providers = providers
    }
}

extension AuthProviderManager {
    func verifyToken(
        using providerType: AuthProvider,
        on req: Request
    ) async throws -> EmployeeIdentityDTO {
        guard let provider = providers.first(where: { $0.name == providerType }) else {
            throw APIError.auth(.unsupportedAuthProvider, message: "Unsupported provider \(providerType)")
        }
        return try await provider.verifyToken(req: req)
    }
    func verifyToken(
        token: String,
        using providerType: AuthProvider,
        on req: Request
    ) async throws -> EmployeeIdentityDTO {
        guard let provider = providers.first(where: { $0.name == providerType }) else {
            throw APIError.auth(.unsupportedAuthProvider, message: "Unsupported provider \(providerType)")
        }
        return try await provider.verifyToken(token: token, req: req)
    }
}
