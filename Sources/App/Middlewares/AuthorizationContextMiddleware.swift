import Vapor
import FlorShopDTOs
import FlorShopAuthClient

struct AuthorizationContextMiddleware: AsyncMiddleware {
    private let resolver: @Sendable (Request, ScopedTokenPayload) async throws -> AuthorizationResponse

    init(
        resolver: @escaping @Sendable (Request, ScopedTokenPayload) async throws -> AuthorizationResponse
    ) {
        self.resolver = resolver
    }

    @Sendable
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        guard let payload = request.scopedTokenPayload else {
            throw ServerAuthErrorCode.scopedTokenMissing
        }

        if request.authorizationContext == nil {
            request.authorizationContext = try await resolver(request, payload)
        }

        return try await next.respond(to: request)
    }
}
