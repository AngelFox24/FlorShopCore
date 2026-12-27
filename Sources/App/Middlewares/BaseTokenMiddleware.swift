import Vapor

struct BaseTokenMiddleware: AsyncMiddleware {
    init() {}

    @Sendable
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let payload = try await request.jwt.selfflorshop.verifyBaseToken()
        request.baseTokenPayload = payload
        return try await next.respond(to: request)
    }
}
