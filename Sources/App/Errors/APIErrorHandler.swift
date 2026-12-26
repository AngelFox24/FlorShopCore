import Vapor
import FlorShopDTOs

enum APIErrorHandler {
    static func makeResponse(_ error: any Error, on req: Request) -> Response {
        switch error {
        case let apiError as APIError:
            return makeAPIErrorResponse(apiError, on: req)
        case let authCode as ServerAuthErrorCode:
            guard authCode != .unknown else {
                req.logger.error("Unknown auth error code on request \(req.id)")
                return fallback500(on: req)
            }
            return makeAPIErrorResponse(
                .auth(authCode, message: authCode.technicalMessage),
                on: req
            )
        case is DecodingError:
            return makeAPIErrorResponse(
                .business(.invalidRequest, message: "Invalid request body"),
                on: req
            )
        case let abort as any AbortError where abort.status == .badRequest || abort.status == .unsupportedMediaType:
            return makeAPIErrorResponse(
                .business(.invalidRequest, message: abort.reason),
                on: req
            )
        case is RouteNotFound:
            return routingFallback(status: .notFound, message: "Not Found", on: req)
        case let abort as any AbortError where abort.status == .notFound || abort.status == .methodNotAllowed:
            let message = abort.reason.isEmpty ? abort.status.reasonPhrase : abort.reason
            return routingFallback(status: abort.status, message: message, on: req)
        default:
            req.logger.error("Unhandled error for request \(req.id): \(String(reflecting: error))")
            return fallback500(on: req)
        }
    }

    private static func makeAPIErrorResponse(_ error: APIError, on req: Request) -> Response {
        guard !error.isUnknown else {
            req.logger.error("Unknown APIError on request \(req.id): \(error)")
            return fallback500(on: req)
        }
        let body = error.response(requestId: req.id)
        req.logger.warning("API error [\(body.type)-\(body.code)] requestId=\(req.id): \(body.message ?? "")")
        return jsonResponse(status: error.status, body: body, requestId: req.id)
    }

    private static func routingFallback(
        status: HTTPResponseStatus,
        message: String,
        on req: Request
    ) -> Response {
        let body = FallbackErrorResponse(message: message, requestId: req.id)
        return jsonResponse(status: status, body: body, requestId: req.id)
    }

    private static func fallback500(on req: Request) -> Response {
        let body = FallbackErrorResponse(message: "Internal server error", requestId: req.id)
        return jsonResponse(status: .internalServerError, body: body, requestId: req.id)
    }

    private static func jsonResponse<T: Encodable>(
        status: HTTPResponseStatus,
        body: T,
        requestId: String
    ) -> Response {
        let response = Response(status: status)
        response.headers.contentType = .json
        response.headers.replaceOrAdd(name: .xRequestId, value: requestId)
        if let data = try? JSONEncoder().encode(body) {
            response.body = .init(data: data)
        } else {
            let fallback = #"{"message":"Internal server error","requestId":"\#(requestId)"}"#
            response.body = .init(string: fallback)
        }
        return response
    }
}

private struct FallbackErrorResponse: Encodable {
    let message: String
    let requestId: String
}
