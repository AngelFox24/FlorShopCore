import NIOConcurrencyHelpers
import Vapor
import JWT
import FlorShopAuthClient
import FlorShopDTOs

private func mapSelfJWTError(
    _ error: JWTError,
    expired: ServerAuthErrorCode,
    invalid: ServerAuthErrorCode
) -> ServerAuthErrorCode {
    if error.errorType == .claimVerificationFailure, error.failedClaim is ExpirationClaim {
        return expired
    }
    return invalid
}

extension Request.JWT {
    public var selfflorshop: SelfFlorShopAuth {
        .init(_jwt: self)
    }

    public struct SelfFlorShopAuth: Sendable {
        public let _jwt: Request.JWT

        public func verify() async throws -> FlorShopAuthClient.InternalServiceTokenPayload {
            guard let token = _jwt._request.headers.bearerAuthorization?.token else {
                throw ServerAuthErrorCode.internalServiceTokenMissing
            }
            return try await verify(token)
        }

        public func verify(_ token: String) async throws -> FlorShopAuthClient.InternalServiceTokenPayload {
            do {
                let payload = try await _jwt._request.application.jwt.keys.verify(
                    token,
                    as: FlorShopAuthClient.InternalServiceTokenPayload.self
                )
                try validateInternalServiceClaims(payload)
                return payload
            } catch let error as JWTError {
                throw mapSelfJWTError(
                    error,
                    expired: .internalServiceTokenExpired,
                    invalid: .internalServiceTokenInvalid
                )
            } catch let abort as Abort where abort.status == .internalServerError {
                throw InternalServerError(abort.reason)
            }
        }

        public func verifyBaseToken() async throws -> FlorShopAuthClient.BaseTokenPayload {
            guard let token = _jwt._request.headers.first(name: "X-User-BaseToken") else {
                throw ServerAuthErrorCode.baseTokenMissing
            }
            return try await verifyBaseToken(token)
        }

        public func verifyBaseToken(_ token: String) async throws -> FlorShopAuthClient.BaseTokenPayload {
            do {
                return try await _jwt._request.application.jwt.keys.verify(
                    token,
                    as: FlorShopAuthClient.BaseTokenPayload.self
                )
            } catch let error as JWTError {
                throw mapSelfJWTError(
                    error,
                    expired: .baseTokenExpired,
                    invalid: .baseTokenInvalid
                )
            }
        }

        public func verifyScopedToken() async throws -> FlorShopAuthClient.ScopedTokenPayload {
            guard let token = _jwt._request.headers.first(name: "X-User-ScopedToken") else {
                throw ServerAuthErrorCode.scopedTokenMissing
            }
            return try await verifyScopedToken(token)
        }

        public func verifyScopedToken(_ token: String) async throws -> FlorShopAuthClient.ScopedTokenPayload {
            do {
                return try await _jwt._request.application.jwt.keys.verify(
                    token,
                    as: FlorShopAuthClient.ScopedTokenPayload.self
                )
            } catch let error as JWTError {
                throw mapSelfJWTError(
                    error,
                    expired: .scopedTokenExpired,
                    invalid: .scopedTokenInvalid
                )
            }
        }

        private func validateInternalServiceClaims(
            _ payload: FlorShopAuthClient.InternalServiceTokenPayload
        ) throws {
            try payload.exp.verifyNotExpired()
            guard let issuer = Environment.get(EnvironmentVariables.florShopJwtIssuer.rawValue) else {
                throw InternalServerError("\(EnvironmentVariables.florShopJwtIssuer.rawValue) not configured")
            }
            guard payload.iss.value == issuer else {
                throw ServerAuthErrorCode.internalServiceTokenInvalid
            }
            guard payload.aud.value.contains("internal-service") else {
                throw ServerAuthErrorCode.internalServiceTokenInvalid
            }
        }
    }
}
