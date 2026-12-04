import Vapor
import Fluent
import FlorShopDTOs

protocol AuthProviderProtocol: Sendable {
    var name: AuthProvider { get }
    func verifyToken(req: Request) async throws -> EmployeeIdentityDTO
    func verifyToken(token: String, req: Request) async throws -> EmployeeIdentityDTO
}
