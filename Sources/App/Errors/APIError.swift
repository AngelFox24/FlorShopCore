import Vapor
import FlorShopDTOs

enum APIError: Error, Sendable, Equatable {
    case auth(ServerAuthErrorCode, message: String)
    case business(ServerBusinessErrorCode, message: String)

    func response(requestId: String) -> APIErrorResponse {
        switch self {
        case let .auth(code, message):
            .init(type: ErrorCategory.auth.rawValue, code: code.rawValue, message: message, requestId: requestId)
        case let .business(code, message):
            .init(type: ErrorCategory.business.rawValue, code: code.rawValue, message: message, requestId: requestId)
        }
    }

    var status: HTTPResponseStatus {
        switch self {
        case let .auth(code, _):
            return Self.status(for: code)
        case let .business(code, _):
            return Self.status(for: code)
        }
    }

    var isUnknown: Bool {
        switch self {
        case let .auth(code, _):
            return code == .unknown
        case let .business(code, _):
            return code == .unknown
        }
    }

    private static func status(for code: ServerAuthErrorCode) -> HTTPResponseStatus {
        switch code {
        case .baseTokenMissing,
             .baseTokenExpired,
             .baseTokenInvalid,
             .scopedTokenMissing,
             .scopedTokenExpired,
             .scopedTokenInvalid,
             .internalServiceTokenMissing,
             .internalServiceTokenExpired,
             .internalServiceTokenInvalid,
             .refreshTokenInvalid,
             .refreshTokenExpired,
             .refreshTokenRevoked,
             .authorizationCodeNotFound,
             .authorizationCodeExpired,
             .authorizationCodeAlreadyExchanged,
             .exchangeCodeNotFound,
             .exchangeCodeExpired,
             .exchangeCodeNotExchanged,
             .exchangeCodeAlreadyUsed,
             .invalidGoogleToken,
             .userIdentityNotFound,
             .invalidServiceCredentials:
            return .unauthorized
        case .unsupportedAuthProvider:
            return .badRequest
        case .permissionDenied, .scopedTokenCompanyMismatch:
            return .forbidden
        case .unknown:
            return .internalServerError
        }
    }

    private static func status(for code: ServerBusinessErrorCode) -> HTTPResponseStatus {
        switch code {
        case .invalidRequest,
             .invalidAmount,
             .employeeNameRequired,
             .employeeEmailMissing,
             .roleNameRequired,
             .roleOwnerReserved,
             .companyNameRequired,
             .companyRucRequired,
             .subsidiaryNameRequired,
             .subsidiaryUnchanged,
             .productNameRequired,
             .saleCartEmpty,
             .saleTotalMismatch,
             .planFeatureInvalid,
             .planUpgradeNotAllowed,
             .planDowngradeNotAllowed,
             .unsupportedPlatform:
            return .badRequest
        case .employeeLimitReached,
             .systemRoleNotEditable,
             .subsidiaryLimitReached,
             .invitationEmailMismatch,
             .productLimitReached,
             .customerLimitReached:
            return .forbidden
        case .employeeNotFound,
             .employeeSubsidiaryNotFound,
             .roleNotFound,
             .companyNotFound,
             .subsidiaryNotFound,
             .invitationNotFound,
             .productNotFound,
             .productSubsidiaryNotFound,
             .customerNotFound,
             .planNotFound,
             .subscriptionNotFound,
             .paymentNotFound,
             .appConfigNotFound:
            return .notFound
        case .employeeIdentityAlreadyLinked,
             .employeeNameAlreadyExists,
             .employeeAlreadyInSubsidiary,
             .companyNameAlreadyExists,
             .subsidiaryNameAlreadyExists,
             .invitationNotPending,
             .invitationAlreadyPending,
             .invitationAlreadyAccepted,
             .productNameAlreadyExists,
             .productBarcodeAlreadyExists,
             .customerNameAlreadyExists,
             .outOfStock,
             .saleAlreadyExists,
             .saleDetailAlreadyExists,
             .planNameAlreadyExists,
             .planNotAvailable,
             .planNotFounder,
             .founderPlanAlreadyUsed,
             .subscriptionRenewalNotAllowed,
             .paymentOrderAlreadyExists,
             .paymentOrderMalformed,
             .paymentDataMismatch,
             .paymentNotPending,
             .paymentAlreadyPaid:
            return .conflict
        case .invitationExpired:
            return .gone
        case .unknown:
            return .internalServerError
        }
    }
}

extension ServerAuthErrorCode {
    var technicalMessage: String {
        switch self {
        case .baseTokenMissing: return "Base token missing"
        case .baseTokenExpired: return "Base token expired"
        case .baseTokenInvalid: return "Base token invalid"
        case .scopedTokenMissing: return "Scoped token missing"
        case .scopedTokenExpired: return "Scoped token expired"
        case .scopedTokenInvalid: return "Scoped token invalid"
        case .internalServiceTokenMissing: return "Internal service token missing"
        case .internalServiceTokenExpired: return "Internal service token expired"
        case .internalServiceTokenInvalid: return "Internal service token invalid"
        case .refreshTokenInvalid: return "Refresh token invalid"
        case .refreshTokenExpired: return "Refresh token expired"
        case .refreshTokenRevoked: return "Refresh token revoked"
        case .authorizationCodeNotFound: return "Authorization code not found"
        case .authorizationCodeExpired: return "Authorization code expired"
        case .authorizationCodeAlreadyExchanged: return "Authorization code already exchanged"
        case .exchangeCodeNotFound: return "Exchange code not found"
        case .exchangeCodeExpired: return "Exchange code expired"
        case .exchangeCodeNotExchanged: return "Exchange code not exchanged"
        case .exchangeCodeAlreadyUsed: return "Exchange code already used"
        case .unsupportedAuthProvider: return "Unsupported auth provider"
        case .invalidGoogleToken: return "Invalid Google token"
        case .userIdentityNotFound: return "User identity not found"
        case .invalidServiceCredentials: return "Invalid service credentials"
        case .permissionDenied: return "Permission denied"
        case .scopedTokenCompanyMismatch: return "Scoped token company mismatch"
        case .unknown: return "Unknown auth error"
        }
    }
}
