import Vapor
import JWT
import FlorShopDTOs

actor GoogleAuthProvider: AuthProviderProtocol {
    let name = AuthProvider.google    
    func verifyToken(req: Request) async throws -> EmployeeIdentityDTO {
        let verifiedToken: GoogleIdentityToken
        do {
            verifiedToken = try await req.jwt.google.verify()
        } catch let error as JWTError {
            throw APIError.auth(.invalidGoogleToken, message: "Invalid Google token: \(error)")
        } catch let error as DecodingError {
            throw APIError.auth(.invalidGoogleToken, message: "Malformed Google token claims: \(error)")
        } catch let abort as Abort where abort.status == .unauthorized {
            throw APIError.auth(.invalidGoogleToken, message: abort.reason.isEmpty ? "Google token missing" : abort.reason)
        }
        guard let employeeIdentityDTO = verifiedToken.toUserIdentityDTO() else {
            throw APIError.auth(.invalidGoogleToken, message: "google token malformatted")
        }
        return employeeIdentityDTO
    }
    func verifyToken(token: String, req: Request) async throws -> EmployeeIdentityDTO {
        let verifiedToken: GoogleIdentityToken
        do {
            verifiedToken = try await req.jwt.google.verify(token)
        } catch let error as JWTError {
            throw APIError.auth(.invalidGoogleToken, message: "Invalid Google token: \(error)")
        } catch let error as DecodingError {
            throw APIError.auth(.invalidGoogleToken, message: "Malformed Google token claims: \(error)")
        }
        guard let employeeIdentityDTO = verifiedToken.toUserIdentityDTO() else {
            throw APIError.auth(.invalidGoogleToken, message: "google token malformatted")
        }
        return employeeIdentityDTO
    }
}
