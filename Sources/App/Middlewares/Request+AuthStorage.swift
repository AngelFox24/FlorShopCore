import Vapor
import FlorShopDTOs
import FlorShopAuthClient

private struct BaseTokenPayloadKey: StorageKey {
    typealias Value = BaseTokenPayload
}

private struct ScopedTokenPayloadKey: StorageKey {
    typealias Value = ScopedTokenPayload
}

private struct AuthorizationContextKey: StorageKey {
    typealias Value = AuthorizationResponse
}

extension Request {
    var baseTokenPayload: BaseTokenPayload? {
        get { storage[BaseTokenPayloadKey.self] }
        set { storage[BaseTokenPayloadKey.self] = newValue }
    }

    var scopedTokenPayload: ScopedTokenPayload? {
        get { storage[ScopedTokenPayloadKey.self] }
        set { storage[ScopedTokenPayloadKey.self] = newValue }
    }

    var authorizationContext: AuthorizationResponse? {
        get { storage[AuthorizationContextKey.self] }
        set { storage[AuthorizationContextKey.self] = newValue }
    }
}
