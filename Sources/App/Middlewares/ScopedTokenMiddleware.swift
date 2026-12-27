import Vapor

struct ScopedTokenMiddleware: AsyncMiddleware {
    init() {}

    @Sendable
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let payload = try await request.jwt.selfflorshop.verifyScopedToken()
        request.scopedTokenPayload = payload
        return try await next.respond(to: request)
    }
}
