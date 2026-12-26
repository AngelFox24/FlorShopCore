import Vapor
import JWT
import FlorShopDTOs

struct AuthController: RouteCollection {
    let authProviderManager: AuthProviderManager
    let employeeManipulation: EmployeeManipulation
    func boot(routes: any RoutesBuilder) throws {
        let auth = routes.grouped("auth")
        auth.get(use: getKeys)
        auth.post(use: authHandler)
        let free = auth.grouped("free")
        free.get(use: authHandlerFree)
        let refresh = auth.grouped("refresh")
        refresh.post(use: refreshScopedToken)
        let google = auth.grouped("google")
        google.get(use: googleLogin)
        let exchange = auth.grouped("exchange")
        exchange.post(use: exchangeAuthCodeForToken)
        let googleCallbakc = google.grouped("callback")
        googleCallbakc.get(use: googleCallback)
        let internalService = auth.grouped("service-token")
        internalService.post(use: getServiceToken)
        auth.grouped("complete-info").post(use: postAdditionalInfo)
    }
    //MARK: GET: /auth
    func getKeys(req: Request) throws -> Response {
        guard let publicKeyPath = Environment.get(EnvironmentVariables.jwtEcdsaExternalPublicKeyPath.rawValue) else {//Se obtiene en el momento porque se espera que un futuro rote las claves
            throw InternalServerError("Public key \(EnvironmentVariables.jwtEcdsaExternalPublicKeyPath.rawValue) not found in .env.***")
        }

        let publicKey = try ES256PublicKey(pem: String(contentsOfFile: publicKeyPath))
        guard let parameters = publicKey.parameters else {
            throw InternalServerError("Public don't have parameters")
        }
        let jwkJSON = """
        {
            "keys": [
                {
                    "kty": "EC",
                    "use": "sig",
                    "alg": "ES256",
                    "kid": "external-key",
                    "crv": "P-256",
                    "x": "\(parameters.x)",
                    "y": "\(parameters.y)"
                }
            ]
        }
        """
        let response = Response()
        response.headers.add(name: .contentType, value: "application/json")
        // 1️⃣ Cache-Control: permite que los clientes almacenen la respuesta en cache
        // max-age = 24 hora (86400 s) como ejemplo
        response.headers.add(name: .cacheControl, value: "public, max-age=86400")
        
        // 2️⃣ ETag: permite validación condicional con If-None-Match
        let etag = "\"\(jwkJSON.hashValue)\""
        response.headers.add(name: .eTag, value: etag)
        
        // 3️⃣ Comprobación de If-None-Match para responder 304 Not Modified
        if let ifNoneMatch = req.headers.first(name: .ifNoneMatch), ifNoneMatch == etag {
            response.status = .notModified
            response.body = .empty
            return response
        }
        response.body = .init(string: jwkJSON)
        return response
    }
    //MARK: Post: /auth
    @Sendable
    func authHandler(_ req: Request) async throws -> BaseTokenResponse {
        let authRequest = try req.content.decode(AuthRequest.self)
        let employeeIdentityDTO: EmployeeIdentityDTO = try await authProviderManager.verifyToken(using: authRequest.provider, on: req)
        try await employeeManipulation.asociateInvitationIfExist(provider: authRequest.provider, employeeIdentityDTO: employeeIdentityDTO, on: req.db)
        let _ = try await employeeManipulation.asociateEmployee(//asocia si existe
            provider: authRequest.provider,
            employeeIdentityDTO: employeeIdentityDTO,
            on: req.db
        )
        guard let user = try await Employee.findEmployee(
            email: employeeIdentityDTO.email,
            provider: authRequest.provider,
            on: req.db
        ) else {
            throw APIError.auth(.userIdentityNotFound, message: "UserIdentity not found")
        }
        let tokenString = try await TokenService.generateBaseToken(for: user, req: req)
        return BaseTokenResponse(baseToken: tokenString)
    }
    //MARK: GET: auth/free?userCic=
    // TODO(security): development-only endpoint. Remove or protect before production.
    @Sendable
    func authHandlerFree(_ req: Request) async throws -> BaseTokenResponse {
        guard let employeeCic = try? req.query.get(String.self, at: "userCic") else {
            throw APIError.business(.invalidRequest, message: "Must specify a subsidiary id")
        }
        guard let employee = try await Employee.findEmployee(employeeCic: employeeCic, on: req.db) else {
            throw APIError.auth(.userIdentityNotFound, message: "UserIdentity not found")
        }
        let tokenString = try await TokenService.generateBaseToken(for: employee, req: req)
        return BaseTokenResponse(baseToken: tokenString)
    }
    //MARK: Post: auth/refresh
    @Sendable
    func refreshScopedToken(req: Request) async throws -> ScopedTokenResponse {
        guard let refreshTokenDTO = try? req.content.decode(RefreshTokenRequest.self) else {
            throw APIError.business(.invalidRequest, message: "Invalid request, need a refresh token")
        }
        guard let refreshToken = try await RefreshToken.findRefreshScopedToken(token: refreshTokenDTO.refreshToken, on: req.db) else {
            throw APIError.auth(.refreshTokenInvalid, message: "Invalid refresh token")
        }
        try refreshToken.validate()
        let scopedToken = try await TokenService.generateScopedToken(
            employeeSubsidiary: refreshToken.employeeSubsidiary,
            req: req
        )
        return ScopedTokenResponse(scopedToken: scopedToken)
    }
    //MARK: GET: auth/google
    @Sendable
    func googleLogin(req: Request) throws -> Response {
        guard let clientID = Environment.get(EnvironmentVariables.googleClientId.rawValue),
              let redirectURI = Environment.get(EnvironmentVariables.googleRedirectUri.rawValue)
        else {
            throw InternalServerError("Google OAuth is not configured")
        }
        let scope = "openid email profile"
        let googleURL =
        "https://accounts.google.com/o/oauth2/v2/auth" +
        "?client_id=\(clientID)" +
        "&redirect_uri=\(redirectURI)" +
        "&response_type=code" +
        "&scope=\(scope.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!)"
        return req.redirect(to: googleURL)
    }
    //MARK: GET: auth/google/callback
    @Sendable
    func googleCallback(req: Request) async throws -> Response {
        let googleAuthorizationCode = try req.query.get(String.self, at: "code")
        let googleToken = try await exchangeCodeForToken(code: googleAuthorizationCode, req: req)
        let identity = try await authProviderManager.verifyToken(
            token: googleToken.id_token,
            using: .google,
            on: req
        )
        let now = Date()
        let authorizationCode = AuthorizationCode(
            code: Self.generateOpaqueCode(),
            exchangeCode: Self.generateOpaqueCode(),
            email: identity.email,
            provider: .google,
            providerId: identity.providerId,
            name: identity.name,
            picture: identity.picture,
            expiredAt: now.addingTimeInterval(60),
            exchangeExpiredAt: now.addingTimeInterval(15 * 60)
        )
        try await authorizationCode.save(on: req.db)
        var components = URLComponents(string: AppConfig.florShopWebBaseURL + "/auth/complete")
        components?.queryItems = [
            URLQueryItem(name: "code", value: authorizationCode.code)
        ]
        guard let redirectURL = components?.url else {
            throw InternalServerError("Could not build registration redirect URL")
        }
        let response = req.redirect(to: redirectURL.absoluteString)
        response.headers.cacheControl = .init(noStore: true)
        response.headers.add(name: .pragma, value: "no-cache")
        return response

    }
    //MARK: POST: auth/exchange
    @Sendable
    func exchangeAuthCodeForToken(req: Request) async throws -> ExchangeCodeResponse {
        let codeExchangeReq = try req.content.decode(CodeExchangeRequest.self)
        guard let authorizationCode = try await AuthorizationCode.find(code: codeExchangeReq.code, on: req.db) else {
            throw APIError.auth(.authorizationCodeNotFound, message: "This code not found")
        }
        let exchangeCode = try await AuthorizationCode.exchange(code: codeExchangeReq.code, on: req.db)
        let baseToken: String?
        if let employee = try await Employee.findEmployee(email: authorizationCode.email, provider: authorizationCode.provider, on: req.db) {
            baseToken = try await TokenService.generateBaseToken(for: employee, req: req)
            try await authorizationCode.delete(on: req.db)
        } else {
            baseToken = nil
        }
        return ExchangeCodeResponse(exchangeCode: exchangeCode, baseToken: baseToken)
    }
    //MARK: Post: auth/service-token
    @Sendable
    func getServiceToken(req: Request) async throws -> InternalTokenResponse {
        guard let dto = try? req.content.decode(InternalTokenRequest.self) else {
            throw APIError.business(.invalidRequest, message: "Invalid request")
        }
        guard let service = try await InternalService.find(serviceName: dto.service, password: dto.password, on: req.db) else {
            throw APIError.auth(.invalidServiceCredentials, message: "Invalid credentials")
        }
        let token = try await TokenService.generateInternalServiceToken(for: service, req: req)
        return token
    }
    //MARK: POST: /auth/complete-info
    @Sendable
    func postAdditionalInfo(req: Request) async throws -> DefaultResponse {
        let payload = try await req.jwt.selfflorshop.verifyBaseToken()
        guard let dto = try? req.content.decode(AuthAdditionalInfoRequest.self) else {
            throw APIError.business(.invalidRequest, message: "Invalid request")
        }
        guard let employee = try await Employee.findEmployee(employeeCic: payload.sub.value, on: req.db) else {
            throw APIError.business(.employeeNotFound, message: "User not found")
        }
        employee.name = dto.firstName
        employee.lastName = dto.lastName
        employee.phoneNumber = dto.phoneNumber
        try await employee.save(on: req.db)
        return DefaultResponse()
    }
    private static func generateOpaqueCode() -> String {
        let randomData = Data((0..<32).map { _ in UInt8.random(in: 0...255) })
        return randomData.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func exchangeCodeForToken(code: String, req: Request) async throws -> GoogleToken {
        guard
            let clientID = Environment.get(EnvironmentVariables.googleClientId.rawValue),
            let clientSecret = Environment.get(EnvironmentVariables.googleClientSecret.rawValue),
            let redirectURI = Environment.get(EnvironmentVariables.googleRedirectUri.rawValue)
        else {
            throw InternalServerError("Missing env vars")
        }

        let tokenRes = try await req.client.post(URI(string: "https://oauth2.googleapis.com/token")) { tokenReq in
            try tokenReq.content.encode([
                "code": code,
                "client_id": clientID,
                "client_secret": clientSecret,
                "redirect_uri": redirectURI,
                "grant_type": "authorization_code"
            ])
        }
        return try tokenRes.content.decode(GoogleToken.self)
    }
}
struct GoogleToken: Content {
    let access_token: String
    let id_token: String
    let expires_in: Int?
}

