import Vapor

struct RequestIDResponseMiddleware: AsyncMiddleware {
    @Sendable
    func respond(to request: Request, chainingTo next: any AsyncResponder) async throws -> Response {
        let response = try await next.respond(to: request)
        response.headers.replaceOrAdd(name: .xRequestId, value: request.id)
        return response
    }
}
